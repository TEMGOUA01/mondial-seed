import 'package:hive/hive.dart';

part 'current_user.g.dart';

@HiveType(typeId: 1)
class CurrentUser extends HiveObject {
  @HiveField(0)
  final String uid;

  @HiveField(1)
  final String name;

  @HiveField(2)
  final String role;

  @HiveField(3)
  final String storeId;

  CurrentUser({
    required this.uid,
    required this.name,
    required this.role,
    required this.storeId,
  });

  factory CurrentUser.fromAppUser(dynamic appUser) {
    return CurrentUser(
      uid: appUser.id,
      name: appUser.name,
      role: appUser.role,
      storeId: appUser.storeId,
    );
  }
}
