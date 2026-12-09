#!/bin/sh
# Restores a dump made by db-backup.sh, replacing what is in the database now.
# Runs inside the `backup` Kamal accessory. With no argument it lists the backups instead.
#
#   List:     kamal accessory exec backup --reuse "sh /db-restore.sh" -d selfhost
#   Restore:  kamal app stop -d selfhost
#             kamal accessory exec backup --reuse "sh /db-restore.sh scoutplan-<stamp>.dump" -d selfhost
#             kamal app boot -d selfhost
set -eu

if [ $# -eq 0 ]; then
  aws s3 ls "s3://${BACKUP_BUCKET}/db-backups/" --endpoint-url "$BACKUP_ENDPOINT"
  exit 0
fi

name=$(basename "$1")
file="/tmp/${name}"

echo "[restore] downloading ${name}"
aws s3 cp "s3://${BACKUP_BUCKET}/db-backups/${name}" "$file" \
  --endpoint-url "$BACKUP_ENDPOINT" --only-show-errors

echo "[restore] restoring into ${PGDATABASE}"
pg_restore --clean --if-exists --no-owner --single-transaction --dbname="$PGDATABASE" "$file"

rm -f "$file"
echo "[restore] done"
