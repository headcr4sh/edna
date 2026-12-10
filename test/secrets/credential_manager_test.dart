import 'package:edna/secrets/credential_manager.dart';
import 'package:flutter_test/flutter_test.dart';

/// The calls into Windows run on Windows only; the names of the pieces of a
/// long secret are checked everywhere.
void main() {
  test('a long secret is kept in numbered pieces', () {
    expect(CredentialManagerStore.targetsOf('frontier.session').take(3), [
      'com.cathive.edna/frontier.session',
      'com.cathive.edna/frontier.session#1',
      'com.cathive.edna/frontier.session#2',
    ]);
    expect(CredentialManagerStore.maxBlob, 2560);
  });
}
