-- v5.30.0: Five and six player games
-- No schema changes. This migration only seeds the changelog entry for the release.
-- Safe to re-run.

INSERT INTO changelog_releases (id, version, date, title, sort_order)
VALUES (UUID(), '5.30.0', '2026-12-16', 'Five and six player games', 133)
ON DUPLICATE KEY UPDATE date=VALUES(date), title=VALUES(title), sort_order=VALUES(sort_order);

SET @rid = (SELECT id FROM changelog_releases WHERE version = '5.30.0');

DELETE FROM changelog_changes WHERE release_id = @rid;

INSERT INTO changelog_changes (id, release_id, type, text, sort_order) VALUES
  (UUID(), @rid, 'added', 'Five and six player games in the game manager (iPad/iPhone and web). Two players share each long edge and one sits at each end (five players leave one end empty); turn order stays clockwise.', 0),
  (UUID(), @rid, 'added', 'Game manager (iPad/iPhone): background sounds for day and night. Birdsong with an occasional breeze by day; crickets by night, with a rare owl hoot or werewolf howl.', 1),
  (UUID(), @rid, 'added', 'Game manager (iPad/iPhone): a Names panel in the settings menu lists every player''s deck and commanders in full. Seat headers now shorten long names instead of running under the buttons.', 2),
  (UUID(), @rid, 'changed', 'Game manager (iPad/iPhone): five and six player tables start with every drawer closed, and drawers make a soft slide sound as they open and close.', 3),
  (UUID(), @rid, 'improved', 'Game manager (iPhone): seat drawers wrap their chips and scroll when they run out of room, and the plus menu scrolls and has its own close button. The editing, rules and Pair a phone pop-ups fit a small seat.', 4);
