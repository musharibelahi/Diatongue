from fastapi import FastAPI, File, UploadFile, HTTPException, Depends, Header
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, EmailStr
from PIL import Image
from jose import jwt, JWTError
from passlib.context import CryptContext
from pymongo import MongoClient
from bson import ObjectId
from typing import List, Optional
from openai import OpenAI
import numpy as np
import tensorflow as tf

try:
    import tflite_runtime.interpreter as tflite
except ImportError:
    import tensorflow.lite as tflite

import io
import os
from datetime import datetime, timedelta
from dotenv import load_dotenv
from pathlib import Path

load_dotenv()

app = FastAPI(title="DiaTongue Backend")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ----------------------------
# ENV CONFIG
# ----------------------------
MONGODB_URL = os.getenv("MONGODB_URL", "mongodb://localhost:27017")
DATABASE_NAME = os.getenv("DATABASE_NAME", "diatongue_db")
JWT_SECRET_KEY = os.getenv("JWT_SECRET_KEY", "your_super_secret_key_12345")
JWT_ALGORITHM = os.getenv("JWT_ALGORITHM", "HS256")
GROQ_API_KEY = os.getenv("GROQ_API_KEY", "")
GROQ_MODEL = os.getenv("GROQ_MODEL", "llama-3.3-70b-versatile")
MAX_PASSWORD_BYTES = 72

# ----------------------------
# DB SETUP
# ----------------------------
client = MongoClient(MONGODB_URL)
db = client[DATABASE_NAME]

users_collection = db["users"]
scans_collection = db["scans"]
reports_collection = db["reports"]

llm_client = OpenAI(
    api_key=GROQ_API_KEY,
    base_url="https://api.groq.com/openai/v1",
) if GROQ_API_KEY else None

# ----------------------------
# PASSWORD + TOKEN
# ----------------------------
pwd_context = CryptContext(schemes=["pbkdf2_sha256"], deprecated="auto")


def validate_password_length(password: str):
    if len(password.encode("utf-8")) > MAX_PASSWORD_BYTES:
        raise HTTPException(
            status_code=400,
            detail="Password too long. Please use 72 bytes or fewer."
        )


def hash_password(password: str) -> str:
    validate_password_length(password)
    return pwd_context.hash(password)


def verify_password(password: str, hashed_password: str) -> bool:
    validate_password_length(password)
    return pwd_context.verify(password, hashed_password)


def create_access_token(data: dict, expires_minutes: int = 60 * 24):
    to_encode = data.copy()
    expire = datetime.utcnow() + timedelta(minutes=expires_minutes)
    to_encode.update({"exp": expire})
    return jwt.encode(to_encode, JWT_SECRET_KEY, algorithm=JWT_ALGORITHM)


def get_current_user(authorization: str = Header(default=None)):
    if not authorization:
        raise HTTPException(status_code=401, detail="Authorization token missing")

    try:
        parts = authorization.split()
        if len(parts) != 2:
            raise HTTPException(status_code=401, detail="Invalid authorization header")

        scheme, token = parts
        if scheme.lower() != "bearer":
            raise HTTPException(status_code=401, detail="Invalid auth scheme")

        payload = jwt.decode(token, JWT_SECRET_KEY, algorithms=[JWT_ALGORITHM])
        user_id = payload.get("user_id")

        if not user_id:
            raise HTTPException(status_code=401, detail="Invalid token")

        user = users_collection.find_one({"_id": ObjectId(user_id)})
        if not user:
            raise HTTPException(status_code=404, detail="User not found")

        return user

    except HTTPException:
        raise
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid or expired token")
    except Exception:
        raise HTTPException(status_code=401, detail="Authentication failed")


# ----------------------------
# AUTH SCHEMAS
# ----------------------------
class SignUpRequest(BaseModel):
    firstName: str
    email: EmailStr
    password: str


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class ChatMessage(BaseModel):
    role: str
    content: str


class ChatRequest(BaseModel):
    messages: List[ChatMessage]
    latestScan: Optional[dict] = None


class SaveScanRequest(BaseModel):
    result: str
    confidence: float
    rawProbability: Optional[float] = None
    tongueScore: Optional[float] = None
    classifierScore: Optional[float] = None


# ----------------------------
# LOAD MODEL
# ----------------------------
BASE_DIR = Path(__file__).resolve().parent.parent
MODEL_DIR = BASE_DIR / "ai-services" / "model"
TFLITE_MODEL_PATH = MODEL_DIR / "DiaTongue_Model.tflite"
KERAS_MODEL_PATH = MODEL_DIR / "diatongue_model.keras"
H5_MODEL_PATH = MODEL_DIR / "diatongue_model.h5"

interpreter = None
keras_model = None
input_details = None
output_details = None
MODEL_BACKEND = None

if TFLITE_MODEL_PATH.exists():
    interpreter = tflite.Interpreter(model_path=str(TFLITE_MODEL_PATH))
    interpreter.allocate_tensors()
    input_details = interpreter.get_input_details()
    output_details = interpreter.get_output_details()
    MODEL_BACKEND = "tflite"
elif KERAS_MODEL_PATH.exists():
    keras_model = tf.keras.models.load_model(str(KERAS_MODEL_PATH))
    MODEL_BACKEND = "keras"
elif H5_MODEL_PATH.exists():
    keras_model = tf.keras.models.load_model(str(H5_MODEL_PATH))
    MODEL_BACKEND = "keras"
else:
    raise FileNotFoundError(
        "No supported model file found. Expected one of: "
        f"{TFLITE_MODEL_PATH}, {KERAS_MODEL_PATH}, {H5_MODEL_PATH}"
    )


def preprocess_image(image_bytes):
    image = Image.open(io.BytesIO(image_bytes)).convert("RGB")
    image = image.resize((224, 224))
    image_array = np.array(image).astype(np.float32) / 255.0
    image_array = np.expand_dims(image_array, axis=0)
    return image_array


# ----------------------------
# BASIC ROUTES
# ----------------------------
@app.get("/")
def home():
    return {"message": "DiaTongue backend is running"}


# ----------------------------
# AUTH ROUTES
# ----------------------------
@app.post("/auth/signup")
def signup(data: SignUpRequest):
    email = data.email.lower().strip()
    first_name = data.firstName.strip()
    password = data.password

    if not first_name:
        raise HTTPException(status_code=400, detail="First name is required")

    validate_password_length(password)

    existing_user = users_collection.find_one({"email": email})
    if existing_user:
        raise HTTPException(status_code=400, detail="Email already registered")

    user_doc = {
        "firstName": first_name,
        "email": email,
        "passwordHash": hash_password(password),
        "createdAt": datetime.utcnow(),
    }

    result = users_collection.insert_one(user_doc)

    token = create_access_token({"user_id": str(result.inserted_id)})

    return {
        "message": "Signup successful",
        "token": token,
        "user": {
            "id": str(result.inserted_id),
            "firstName": user_doc["firstName"],
            "email": user_doc["email"],
        }
    }


@app.post("/auth/login")
def login(data: LoginRequest):
    email = data.email.lower().strip()
    password = data.password

    validate_password_length(password)

    user = users_collection.find_one({"email": email})
    if not user:
        raise HTTPException(status_code=404, detail="User not found")

    if not verify_password(password, user["passwordHash"]):
        raise HTTPException(status_code=401, detail="Invalid password")

    token = create_access_token({"user_id": str(user["_id"])})

    return {
        "message": "Login successful",
        "token": token,
        "user": {
            "id": str(user["_id"]),
            "firstName": user["firstName"],
            "email": user["email"],
        }
    }


@app.get("/auth/me")
def get_me(current_user=Depends(get_current_user)):
    return {
        "id": str(current_user["_id"]),
        "firstName": current_user["firstName"],
        "email": current_user["email"],
    }


# ----------------------------
# PREDICT ROUTE (server-side prediction + save)
# ----------------------------
@app.post("/predict")
async def predict(
    file: UploadFile = File(...),
    current_user=Depends(get_current_user)
):
    try:
        image_bytes = await file.read()
        input_data = preprocess_image(image_bytes)

        if MODEL_BACKEND == "tflite":
            interpreter.set_tensor(input_details[0]["index"], input_data)
            interpreter.invoke()
            output = interpreter.get_tensor(output_details[0]["index"])
            prob = float(output[0][0])
        else:
            output = keras_model.predict(input_data, verbose=0)
            prob = float(output[0][0])

        prediction = "Non-Diabetic" if prob > 0.5 else "Diabetic"
        confidence = prob if prob > 0.5 else (1 - prob)

        scan_doc = {
            "userId": str(current_user["_id"]),
            "result": prediction,
            "confidence": round(confidence * 100, 2),
            "rawProbability": round(prob, 4),
            "createdAt": datetime.utcnow(),
        }

        scan_result = scans_collection.insert_one(scan_doc)

        return {
            "prediction": prediction,
            "confidence": round(confidence * 100, 2),
            "raw_probability": round(prob, 4),
            "scanId": str(scan_result.inserted_id),
            "savedForUser": current_user["firstName"]
        }

    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ----------------------------
# SAVE LOCAL SCAN ROUTE (for on-device TFLite app)
# ----------------------------
@app.post("/scans/save")
def save_local_scan(
    data: SaveScanRequest,
    current_user=Depends(get_current_user)
):
    try:
        result_text = data.result.strip()
        if not result_text:
            raise HTTPException(status_code=400, detail="Result is required")

        scan_doc = {
            "userId": str(current_user["_id"]),
            "result": result_text,
            "confidence": round(float(data.confidence), 2),
            "rawProbability": round(float(data.rawProbability), 4)
            if data.rawProbability is not None else None,
            "tongueScore": round(float(data.tongueScore), 4)
            if data.tongueScore is not None else None,
            "classifierScore": round(float(data.classifierScore), 4)
            if data.classifierScore is not None else None,
            "createdAt": datetime.utcnow(),
        }

        scan_result = scans_collection.insert_one(scan_doc)

        return {
            "message": "Scan saved successfully",
            "scanId": str(scan_result.inserted_id),
            "result": scan_doc["result"],
            "confidence": scan_doc["confidence"],
            "rawProbability": scan_doc["rawProbability"],
            "tongueScore": scan_doc["tongueScore"],
            "classifierScore": scan_doc["classifierScore"],
            "createdAt": scan_doc["createdAt"].isoformat(),
        }

    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


# ----------------------------
# HISTORY ROUTE
# ----------------------------
@app.get("/scans/history")
def get_scan_history(current_user=Depends(get_current_user)):
    scans = list(
        scans_collection.find({"userId": str(current_user["_id"])}).sort("createdAt", -1)
    )

    result = []
    for scan in scans:
        result.append({
            "id": str(scan["_id"]),
            "result": scan["result"],
            "confidence": scan["confidence"],
            "rawProbability": scan.get("rawProbability"),
            "tongueScore": scan.get("tongueScore"),
            "classifierScore": scan.get("classifierScore"),
            "createdAt": scan["createdAt"].isoformat() if scan.get("createdAt") else None,
        })

    return result


# ----------------------------
# LATEST SCAN ROUTE
# ----------------------------
@app.get("/scans/latest")
def get_latest_scan(current_user=Depends(get_current_user)):
    scan = scans_collection.find_one(
        {"userId": str(current_user["_id"])},
        sort=[("createdAt", -1)]
    )

    if not scan:
        return {"message": "No scan found"}

    return {
        "id": str(scan["_id"]),
        "result": scan["result"],
        "confidence": scan["confidence"],
        "rawProbability": scan.get("rawProbability"),
        "tongueScore": scan.get("tongueScore"),
        "classifierScore": scan.get("classifierScore"),
        "createdAt": scan["createdAt"].isoformat() if scan.get("createdAt") else None,
    }


# ----------------------------
# LOCAL CHAT FALLBACK
# ----------------------------
def build_local_chat_reply(user_text: str, latest_scan: Optional[dict], user_name: str) -> str:
    text = user_text.lower().strip()

    if any(word in text for word in ["hi", "hello", "hey", "salam", "assalam"]):
        return (
            f"Hi {user_name}, I am your DiaTongue AI assistant. "
            f"You can ask me about your scan result, Type 2 diabetes, symptoms, prevention, "
            f"and tongue photo tips."
        )

    if "scan" in text or "result" in text:
        if latest_scan:
            result = latest_scan.get("result", "--")
            confidence = latest_scan.get("confidence", "--")
            return (
                f"Your latest scan result is {result} with a confidence of {confidence}%. "
                f"This is a screening result, not a final medical diagnosis. "
                f"If you are concerned, please consult a doctor."
            )
        return (
            "No latest scan is available in your account yet. "
            "Please perform a new scan first."
        )

    if "type 2" in text or "t2dm" in text or "diabetes" in text:
        return (
            "Type 2 diabetes is a condition in which the body does not use insulin properly, "
            "which can lead to high blood sugar levels. Common symptoms may include increased thirst, "
            "frequent urination, tiredness, and blurred vision."
        )

    if "symptom" in text or "symptoms" in text:
        return (
            "Common symptoms of Type 2 diabetes may include increased thirst, frequent urination, "
            "fatigue, increased hunger, blurred vision, and slow wound healing."
        )

    if "prevent" in text or "prevention" in text or "control" in text:
        return (
            "To reduce the risk of Type 2 diabetes, healthy eating, regular exercise, "
            "weight control, reducing sugary drinks, and routine medical checkups are helpful."
        )

    if "photo" in text or "picture" in text or "image" in text or "tongue" in text:
        return (
            "For a better tongue photo, use good lighting, avoid blurry images, "
            "make sure the tongue is clearly visible, keep the camera focused, and use a simple background."
        )

    if "diet" in text or "food" in text:
        return (
            "For general guidance, a balanced diet, less sugar, more fiber, vegetables, "
            "and controlled portions are helpful. For a personalized diet plan, consult a doctor or dietitian."
        )

    return (
        "I can help you with your scan result, Type 2 diabetes, symptoms, prevention, diet guidance, "
        "and tongue photo tips. Please ask your specific question."
    )


# ----------------------------
# AI CHAT ROUTE
# ----------------------------
@app.post("/chat")
def chat_with_ai(data: ChatRequest, current_user=Depends(get_current_user)):
    if not data.messages:
        raise HTTPException(status_code=400, detail="No messages provided")

    user_name = current_user.get("firstName", "User")
    latest_scan = data.latestScan if data.latestScan else None

    last_user_message = ""
    for msg in reversed(data.messages):
        if msg.role.lower() == "user":
            last_user_message = msg.content.strip()
            break

    if not last_user_message:
        return {
            "reply": "Please type your question, and I will help you.",
            "model": "local-fallback",
        }

    latest_scan_context = "No recent scan available."
    if latest_scan:
        latest_scan_context = (
            f"Latest scan result: {latest_scan.get('result', '--')}, "
            f"confidence: {latest_scan.get('confidence', '--')}%, "
            f"date: {latest_scan.get('createdAt', '--')}."
        )

    conversation_text = "\n".join(
        [f"{msg.role.upper()}: {msg.content}" for msg in data.messages[-12:]]
    )

    instructions = """
You are DiaTongue AI Assistant inside a diabetes screening app.

Rules:
- Always reply in English.
- Reply in a helpful, simple, friendly tone.
- Keep answers concise and practical.
- You may explain scan meaning, Type 2 diabetes basics, healthy habits, and tongue photo tips.
- Do not claim to diagnose disease.
- If user mentions emergency or severe symptoms, advise immediate medical care.
- If user asks about scan results, use the scan context if available.
""".strip()

    input_text = f"""
User name: {user_name}
Scan context: {latest_scan_context}

Conversation:
{conversation_text}

Now write the assistant's next reply only.
""".strip()

    if not llm_client:
        return {
            "reply": build_local_chat_reply(last_user_message, latest_scan, user_name),
            "model": "local-fallback",
        }

    try:
        response = llm_client.chat.completions.create(
            model=GROQ_MODEL,
            messages=[
                {"role": "system", "content": instructions},
                {"role": "user", "content": input_text},
            ],
            temperature=0.3,
        )

        reply = (
            response.choices[0].message.content.strip()
            if response.choices
            and response.choices[0].message
            and response.choices[0].message.content
            else ""
        )

        if not reply:
            reply = build_local_chat_reply(last_user_message, latest_scan, user_name)

        return {
            "reply": reply,
            "model": GROQ_MODEL,
        }

    except Exception as e:
        return {
            "reply": build_local_chat_reply(last_user_message, latest_scan, user_name),
            "model": "local-fallback",
            "warning": str(e),
        }