-- v5.30.1: Security fixes
-- No schema changes. This migration only seeds the changelog entry for the release.
-- Safe to re-run.

INSERT INTO changelog_releases (id, version, date, title, sort_order)
VALUES (UUID(), '5.30.1', '2026-12-18', 'Security fixes', 134)
ON DUPLICATE KEY UPDATE date=VALUES(date), title=VALUES(title), sort_order=VALUES(sort_order);

SET @rid = (SELECT id FROM changelog_releases WHERE version = '5.30.1');

DELETE FROM changelog_changes WHERE release_id = @rid;

INSERT INTO changelog_changes (id, release_id, type, text, sort_order) VALUES
  (UUID(), @rid, 'fixed', 'Upgraded Next.js to 16.5.2, the December 15 security release, across the main app and the Rules Guru. It closes eight advisories, including a middleware authorization bypass, credential disclosure through Server Action redirects, two denial-of-service issues, and a cross-site scripting flaw in link prefetching.', 0);
