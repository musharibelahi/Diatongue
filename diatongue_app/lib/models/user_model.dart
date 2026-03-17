class UserModel {
  final String id;
  final String firstName;
  final String email;
  final String token;

  UserModel({
    required this.id,
    required this.firstName,
    required this.email,
    required this.token,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final user = json['user'];

    return UserModel(
      id: user['id'],
      firstName: user['firstName'],
      email: user['email'],
      token: json['token'],
    );
  }
}