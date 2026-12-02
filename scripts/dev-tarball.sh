#!/usr/bin/env bash
# Only for testing changes before they are on GitHub: pack the committed tree,
# upload it to your bucket and print a one-hour download URL for ONEBOX_TARBALL.
# Needs a Spaces key that can write to $BUCKET (AWS_ACCESS_KEY_ID/AWS_SECRET_ACCESS_KEY).
. "$(dirname "$0")/lib.sh"
: "${BUCKET:?set BUCKET}"
EP="https://${REGION}.digitaloceanspaces.com"
key="dev/onebox-$(code_rev).tar.gz"
git -C "$ROOT" archive --format=tar.gz --prefix=onebox/ HEAD | \
  aws --endpoint-url "$EP" --region us-east-1 s3 cp - "s3://$BUCKET/$key" --only-show-errors
aws --endpoint-url "$EP" --region us-east-1 s3 presign "s3://$BUCKET/$key" --expires-in 3600
