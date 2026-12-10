-- v5.29.0: Speed, Enduring Story and day/night
-- No schema changes. This migration only seeds the changelog entry for the release.
-- Safe to re-run.

INSERT INTO changelog_releases (id, version, date, title, sort_order)
VALUES (UUID(), '5.29.0', '2026-12-10', 'Speed, Enduring Story and day/night', 132)
ON DUPLICATE KEY UPDATE date=VALUES(date), title=VALUES(title), sort_order=VALUES(sort_order);

SET @rid = (SELECT id FROM changelog_releases WHERE version = '5.29.0');

DELETE FROM changelog_changes WHERE release_id = @rid;

INSERT INTO changelog_changes (id, release_id, type, text, sort_order) VALUES
  (UUID(), @rid, 'added', 'Speed counter on every seat (web and iPad/iPhone): runs from 0 to 4 with an analog speedometer that lights a segment per point. The row reads "Start Your Engines!" at 0 and "Max Speed!" at 4, where the value shows MAX and a chequered flag joins the header. An engine revs each time speed goes up.', 0),
  (UUID(), @rid, 'added', 'Enduring Story (The Hobbit''s storied mechanic) as a player status. When a player gains it, every other seat gets an angled sheet of parchment with that player''s commander portrait and unreadable script; with two or more sheets the counters get a frosted backing so they stay readable.', 1),
  (UUID(), @rid, 'added', 'Day and night: a control in the centre zone sets day or night (hold to clear). The board takes a warm light by day and a starry blue by night, the sun or moon crosses the table on each change, and each turn block shows an outlined DAY or NIGHT label.', 2),
  (UUID(), @rid, 'added', 'Game manager (iPad/iPhone): Side by Side seating for four-player games, set on the New Game page. Two players sit along each long edge facing the other pair; turn order stays clockwise.', 3),
  (UUID(), @rid, 'changed', 'The game log and the Rules Guru''s view of a live game now include speed, Enduring Story and day/night. Other players'' commander badges show speed as the gauge alone, or the flag at max.', 4),
  (UUID(), @rid, 'changed', 'Game manager (iPad/iPhone), Two-Headed Giant: a team with a custom name shows each head by its commander instead of by player.', 5),
  (UUID(), @rid, 'fixed', 'Counter rows with a one-digit limit (speed''s /4) now line up with rows that show /10 or /21.', 6);
