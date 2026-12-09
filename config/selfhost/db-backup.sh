#!/bin/sh
# Dumps the production database and uploads it to the backups bucket (BACKUP_BUCKET) under
# db-backups/. Uploaded files don't need this: they already live in their own B2 bucket.
# Runs inside the `backup` Kamal accessory (see config/deploy.selfhost.yml), which supplies
# PG* connection settings and AWS_* credentials for B2's S3-compatible API.
#
#   One now:   kamal accessory exec backup --reuse "sh /db-backup.sh" -d selfhost
#   Retention: a lifecycle rule on the db-backups/ prefix in the B2 console (see SELFHOST.md).
set -eu

stamp=$(date -u +%Y-%m-%dT%H%M%SZ)
file="/tmp/scoutplan-${stamp}.dump"

echo "[backup] dumping ${PGDATABASE} at ${stamp}"
# Custom format is compressed and restores selectively with pg_restore.
pg_dump --format=custom --no-owner --file="$file"

echo "[backup] uploading $(du -h "$file" | cut -f1) to s3://${BACKUP_BUCKET}/db-backups/"
aws s3 cp "$file" "s3://${BACKUP_BUCKET}/db-backups/scoutplan-${stamp}.dump" \
  --endpoint-url "$BACKUP_ENDPOINT" --only-show-errors

rm -f "$file"
echo "[backup] done"
