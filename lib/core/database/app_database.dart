import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Profiles,
    LocalAccounts,
    Groups,
    GroupMembers,
    GroupInvitations,
    Expenses,
    ExpenseShares,
    Settlements,
    SyncOutbox,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 1;

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'talangin_local');
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement(
            'CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_username_lower '
            'ON profiles (lower(username))',
          );
          await customStatement(
            'CREATE UNIQUE INDEX IF NOT EXISTS idx_groups_invite_code_upper '
            'ON groups (upper(invite_code))',
          );
          await customStatement(
            'CREATE UNIQUE INDEX IF NOT EXISTS idx_expense_shares_unique '
            'ON expense_shares (expense_id, member_id)',
          );
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}

