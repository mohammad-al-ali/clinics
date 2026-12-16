-- D34, D72, OFFLINE_SYNC.md: a device that was offline chooses the id of what it creates and may send
-- the request again. The hash of the first request tells an exact repeat from a different request
-- that reuses the id. Rows made before this keep NULL and are never matched as a repeat.
ALTER TABLE patients ADD COLUMN request_hash CHAR(64) CHARACTER SET ascii NULL;

ALTER TABLE dental_visits ADD COLUMN request_hash CHAR(64) CHARACTER SET ascii NULL;
