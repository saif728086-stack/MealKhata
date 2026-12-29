import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';

void main() {
  test('shared expense shows per-person share', () {
    const entry = AccountEntry(
      id: 'e1',
      table: 'expenses',
      title: 'অন্যান্য খরচ',
      amount: 500,
      date: '2026-12-29',
      memberName: 'rafi',
      shareNames: ['rafi', 'rayhan', 'soikot', 'saif hasan', 'rakib'],
    );
    expect(entry.isSharedExpense, isTrue);
    expect(entry.perPersonShare, 100);
  });

  test('single expense subject is share member, not creator', () {
    const entry = AccountEntry(
      id: 'e3',
      table: 'expenses',
      title: 'অন্যান্য খরচ',
      amount: 1100,
      date: '2026-12-30',
      memberName: 'rafi',
      shareNames: ['saif hasan'],
    );
    expect(entry.subjectName, 'saif hasan');
  });

  test('single expense is not shared', () {
    const entry = AccountEntry(
      id: 'e2',
      table: 'expenses',
      title: 'অন্যান্য খরচ',
      amount: 500,
      date: '2026-12-29',
      memberName: 'rafi',
      shareNames: ['rafi'],
    );
    expect(entry.isSharedExpense, isFalse);
    expect(entry.perPersonShare, 500);
  });
}
