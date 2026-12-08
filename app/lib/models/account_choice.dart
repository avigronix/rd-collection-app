import 'customer.dart';
import 'rd_account.dart';

/// Account chunne wali list ki ek line: customer + uska account.
class AccountChoice {
  const AccountChoice(this.customer, this.account);

  final Customer customer;
  final RdAccount account;
}
