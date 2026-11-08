import 'dart:convert' show utf8;
import 'dart:io' show HttpClient, SecurityContext;

/// The HTTPS certificate every E.D.N.A. server presents and its private key.
///
/// Frontier only sends players back to an `https` address, see
/// `FrontierAuth.redirectUri`, while players run E.D.N.A. on machines nobody
/// holds a certificate for - so E.D.N.A. brings one: self-signed, valid for
/// `localhost`, the same for every install. Clients of a server reached at
/// another address accept it without checking it, and a browser shows a warning
/// the player has to step through once per server.
/// shortcut: one key shipped with the app, accepted blindly by clients; to be
/// replaced by a certificate each server generates for itself on its first run.
SecurityContext ednaServerSecurityContext() => SecurityContext()
  ..useCertificateChainBytes(utf8.encode(ednaSelfSignedCertificatePem))
  ..usePrivateKeyBytes(utf8.encode(ednaSelfSignedPrivateKeyPem));

/// PEM of the certificate of [ednaServerSecurityContext].
const String ednaSelfSignedCertificatePem = """-----BEGIN CERTIFICATE-----
MIIDgjCCAmqgAwIBAgIUF3ntE1uXkPfj/1Fd/LkP2rcHivowDQYJKoZIhvcNAQEL
BQAwSTEYMBYGA1UEAwwPRS5ELk4uQS4gc2VydmVyMSAwHgYDVQQKDBdGcm9udGll
ciBsb2NhbCB1c2Ugb25seTELMAkGA1UEBhMCR0IwIBcNMjYxMTExMTQxOTU1WhgP
MjEyNjEwMTgxNDE5NTVaMEkxGDAWBgNVBAMMD0UuRC5OLkEuIHNlcnZlcjEgMB4G
A1UECgwXRnJvbnRpZXIgbG9jYWwgdXNlIG9ubHkxCzAJBgNVBAYTAkdCMIIBIjAN
BgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA0FfzOwuTx4HB0Uu5amTDNiFBJrrL
MMLL8s1IBlYtDtERXlMTy+zJgKqjCnnDchtl8EQyR31r3xYt+2QQssVRZ3fUwvI5
KY51rPF1HLOV/whKbMmM/ugP6rehZbIxbLI+0NuoHhEM6EKqV24DEx6MvbxetBCx
Oow5FZxanyicFxk7TrSYr8lA2Ef16EROG1vy6QYwHT0drocn0jMjPkp4xrIn1UGZ
wRwcmOe3nQX2DZO6pUw+Uh0AqDCh1IM23yV9PZs3fvQVLSYtVxY3ygVUQduRHSG6
U8vDLL0944jSOpgtWoyyiDQhUeSYXL6VuG11uLzUH0H2f7eM2G9JGRc/mQIDAQAB
o2AwXjAdBgNVHQ4EFgQURjU/eppGK7rBENiom0xLFa+O0JMwLAYDVR0RBCUwI4IJ
bG9jYWxob3N0hwR/AAABhxAAAAAAAAAAAAAAAAAAAAABMA8GA1UdEwEB/wQFMAMB
Af8wDQYJKoZIhvcNAQELBQADggEBAE161Zu7i7K3DWu2Ob2GfoA/rsCZ8Lh91oGe
abVbcDjKGu4N185F0+Ejtq1yrGbNEgxHScVynppd7hoqnnUr/Xl+deiWnCCJwHcR
HuxJbtoLyn1bnArSGWt6pTH0JUSxTyFE7JeSluTmuWnZnN4QnDZdr5+PvlzMjdeL
1DOTBScdaXvPMj40KESF0NJ6MqFrNqwa2D8az8plxG/0if1+VSwvtQQVmvPc2gU9
xTA20+0itu1w15CyoTBJJXx0qlqE4Wr0tb8Htm8kih4bW112Y4D6XQytXjXyL+Ry
bBRxZuDBASgKjayBRVUEihF1I4ywf4quq+HScavXjTsycN6RJYU=
-----END CERTIFICATE-----""";

/// PEM of the private key belonging to [ednaSelfSignedCertificatePem].
///
/// Public on purpose: it protects no secret, E.D.N.A. only talks to itself
/// with it and players log in at Frontier, not here.
const String ednaSelfSignedPrivateKeyPem = """-----BEGIN PRIVATE KEY-----
MIIEvgIBADANBgkqhkiG9w0BAQEFAASCBKgwggSkAgEAAoIBAQDQV/M7C5PHgcHR
S7lqZMM2IUEmusswwsvyzUgGVi0O0RFeUxPL7MmAqqMKecNyG2XwRDJHfWvfFi37
ZBCyxVFnd9TC8jkpjnWs8XUcs5X/CEpsyYz+6A/qt6FlsjFssj7Q26geEQzoQqpX
bgMTHoy9vF60ELE6jDkVnFqfKJwXGTtOtJivyUDYR/XoRE4bW/LpBjAdPR2uhyfS
MyM+SnjGsifVQZnBHByY57edBfYNk7qlTD5SHQCoMKHUgzbfJX09mzd+9BUtJi1X
FjfKBVRB25EdIbpTy8MsvT3jiNI6mC1ajLKINCFR5JhcvpW4bXW4vNQfQfZ/t4zY
b0kZFz+ZAgMBAAECggEANMX6afvqQHBpQFMukbkZS4ZL4vwQyPamw4dlFZnRiv3B
KQPhMVf2yJ0wdFBYhfhTr3MOy1YFM3qCRjnYEvhxQMS1Q3YorZKU0yxMTmtc9L9M
XtcE3HK6yWkfPEvRQie6SpxBLvCBtPlh/Yhzxe2Il+z1jiXmRp7LPOKgf81BEIZS
JD71Y6bBOD/Cnsmv6fJH/M4/UKuiWlH6sQZPm+w/BrcEhFoNlG0qgeAtgE/KRno/
mTolj9SXGNrlqSgEsX86a6500GK4XWbeMGUSWsuxr6f1Kr9LoVSERkb30/v85c7G
9KzEgT3+9flmy7yTDMZnD2AKdJXUoA6A4tmwmxftcwKBgQDnfkhyDWroA9GxUdsZ
5+nQBcjt1rZMHfQBkfnmXG9lc/kHup4uEaAFDXyAQ2PKSAMiGu6oOkDhonLY+tpF
OGW/8NLGWLrOdoZYL1lVyI87SypknA1o9shcS9oLMY4swckuMaD0GBXIGSSq4TYY
A1KaEOCmCI8ACHI5fIMTqO9g6wKBgQDmZkjLsZBeIoBa/HLM7kFp+G6gySUp0jPQ
s5rp7YohWW5Cbweo3pfAPpJvLNSQ8j1fwoqSwT6EdNQFkBEtpbt9/0kX9o5jycgY
lpLnBQfUDmRs1qERt8+pfGQv7YfuAj9d+lxaxzW7Tw8C4JsZnFDnfLmxbeTa2SW2
hwoMqvDgiwKBgEPkuLCimMklXZnI7R6i8uMs3ypKP7sBSfAv9QAH+i/iHJaUuBHA
35K7ytj/asQH7MtS5M34D9FdSJu0rtGAYe8yXU8I9PjasDoq4OOU59U3DV7mmdRA
FLFlGbUQuqcLyso+ifstGS5PmX54gNn4F4DSFGD9v5r93ypXB0Z71IEzAoGBANd0
c0K4q8676NgtF5X4gAd/IMUPFMfFIFtcedOkJPYG0YsilUEf1z0Zxopcm/Nn9Gjm
Xfva5oGrVtJU5RuQzoKHBm14TbOXcJ09weZz19xAET2OgFU3VOSjxHTlZaX3SBa0
F0V04RRmXB1OuPv8J9Qx2NzJbagSRKgqJAWwnUz9AoGBAKvZRAZ5xuqHCGjlXk7B
XHTXyajNNdojZ8u6v+m6Ygas+kmxZsfV267j93x+5UGfq20ctzsKqTOhGsnuMQSk
B8dIAzr9oDTHN203/9dqkddqg2AmGzHRce+2Ml4phJxeS+IjARtdZGi0RN+Ow2Uh
767KVlUnT23udgLyQf5PgazZ
-----END PRIVATE KEY-----""";

/// An HTTP client which trusts the [ednaSelfSignedCertificatePem] of an
/// E.D.N.A. server at whatever address it was reached at.
///
/// Trusted blindly: a server announces itself with a self-signed certificate,
/// so there is nothing to verify against. Never use this for requests to
/// Frontier, whose answer must be a real certificate.
/// shortcut: no certificate pinning, add it once per-install certificates
/// replace the shipped one.
HttpClient ednaClientTrustingSelfSignedServers() =>
    HttpClient()
      ..badCertificateCallback = (final certificate, final host, final port) =>
          true;
