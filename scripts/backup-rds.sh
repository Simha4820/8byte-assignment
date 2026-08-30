#!/bin/bash
set -euo pipefail

PROJECT_NAME="${PROJECT_NAME:-bookstore}"
ENVIRONMENT="${ENVIRONMENT:-staging}"
AWS_REGION="${AWS_REGION:-ap-south-1}"
RETENTION_DAYS="${RETENTION_DAYS:-30}"

DB_IDENTIFIER="${PROJECT_NAME}-${ENVIRONMENT}-db"
SNAPSHOT_ID="${DB_IDENTIFIER}-$(date +%Y%m%d-%H%M%S)"

echo "=== RDS Backup Script ==="
echo "Database: ${DB_IDENTIFIER}"
echo "Snapshot: ${SNAPSHOT_ID}"
echo "Region:   ${AWS_REGION}"

echo "Creating manual snapshot..."
aws rds create-db-snapshot \
  --db-instance-identifier "${DB_IDENTIFIER}" \
  --db-snapshot-identifier "${SNAPSHOT_ID}" \
  --region "${AWS_REGION}" \
  --tags Key=Project,Value="${PROJECT_NAME}" Key=Environment,Value="${ENVIRONMENT}" Key=CreatedBy,Value="backup-script"

echo "Waiting for snapshot to complete..."
aws rds wait db-snapshot-available \
  --db-snapshot-identifier "${SNAPSHOT_ID}" \
  --region "${AWS_REGION}"

echo "Snapshot ${SNAPSHOT_ID} created successfully."

echo "Cleaning up snapshots older than ${RETENTION_DAYS} days..."
CUTOFF_DATE=$(date -d "-${RETENTION_DAYS} days" +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -v-${RETENTION_DAYS}d +%Y-%m-%dT%H:%M:%S)

OLD_SNAPSHOTS=$(aws rds describe-db-snapshots \
  --db-instance-identifier "${DB_IDENTIFIER}" \
  --snapshot-type manual \
  --region "${AWS_REGION}" \
  --query "DBSnapshots[?SnapshotCreateTime<='${CUTOFF_DATE}'].DBSnapshotIdentifier" \
  --output text)

if [ -n "${OLD_SNAPSHOTS}" ] && [ "${OLD_SNAPSHOTS}" != "None" ]; then
  for snapshot in ${OLD_SNAPSHOTS}; do
    echo "Deleting old snapshot: ${snapshot}"
    aws rds delete-db-snapshot \
      --db-snapshot-identifier "${snapshot}" \
      --region "${AWS_REGION}"
  done
  echo "Old snapshots cleaned up."
else
  echo "No old snapshots to clean up."
fi

echo "=== Backup complete ==="
