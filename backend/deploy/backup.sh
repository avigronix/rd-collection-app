#!/bin/bash
# Roz raat database ka backup (14 din ke rakhta hai). cron:  30 2 * * * /home/rdapp/RD_Collection_App/backend/deploy/backup.sh
# Backup file me customer data hai — kisi ko na dein. Hafte me ek baar ek copy server se bahar (Google Drive/laptop) rakhein.
set -e
DIR=/home/rdapp/backups
mkdir -p "$DIR"
pg_dump -Fc rd_collection > "$DIR/rd_$(date +%F).dump"
find "$DIR" -name 'rd_*.dump' -mtime +14 -delete
