import 'package:flutter_test/flutter_test.dart';
import 'package:mekanzeka_app/features/github/data/github_service.dart';

void main() {
  group('GithubService.validateRepo', () {
    test('accepts owner/name', () {
      expect(GithubService.validateRepo('akilos/Yeniaet'), isNull);
      expect(GithubService.validateRepo(' a-b/c_d.e '), isNull);
    });

    test('rejects malformed input', () {
      for (final bad in ['', 'onlyname', 'a/b/c', '../x', 'a/..', 'a/b c', '/b']) {
        expect(GithubService.validateRepo(bad), isNotNull, reason: bad);
      }
    });
  });

  group('GithubService.parseBranches', () {
    test('splits on comma and whitespace, dedups, keeps order', () {
      expect(GithubService.parseBranches('main, dev  release,main'),
          ['main', 'dev', 'release']);
    });

    test('empty input yields empty list', () {
      expect(GithubService.parseBranches('  , ,'), isEmpty);
    });
  });
}
