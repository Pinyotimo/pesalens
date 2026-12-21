import 'package:flutter_test/flutter_test.dart';
import 'package:mpesa_planner/core/network_policy.dart';

void main() {
  test('https is always fine', () {
    expect(transportProblem(Uri.parse('https://example.com/nse.json')), isNull);
  });

  test('http is allowed for local and private addresses', () {
    for (final u in [
      'http://10.0.2.2:3000/categorize',
      'http://192.168.1.10:3000/api/nse',
      'http://172.16.5.4/x',
      'http://172.31.255.1/x',
      'http://localhost:3000',
      'http://127.0.0.1:3000',
      'http://my-pc.local:3000',
      'http://[::1]:3000',
    ]) {
      expect(transportProblem(Uri.parse(u)), isNull, reason: u);
    }
  });

  test('http to a remote host is refused', () {
    for (final u in [
      'http://example.com/nse.json',
      'http://8.8.8.8/x',
      'http://172.32.0.1/x', // just outside 172.16/12
      'http://192.169.1.1/x',
      'http://11.0.0.1/x',
    ]) {
      expect(transportProblem(Uri.parse(u)), isNotNull, reason: u);
    }
  });

  test('other schemes and missing hosts are refused', () {
    expect(transportProblem(Uri.parse('ftp://192.168.1.2/x')), isNotNull);
    expect(transportProblem(Uri.parse('http:///x')), isNotNull);
    expect(transportProblem(Uri.parse('not a url')), isNotNull);
  });
}
