#!/usr/bin/env bash
set -euo pipefail

# One-click docker/.env generator for Readest single-domain HTTPS self-hosting.
# Usage: ./deploy/self-hosted/init-env.sh readest.example.com

DOMAIN="${1:-}"
if [ -z "$DOMAIN" ]; then
  read -rp "Enter your public domain (e.g. readest.example.com): " DOMAIN
fi
DOMAIN="${DOMAIN#https://}"
DOMAIN="${DOMAIN#http://}"
DOMAIN="${DOMAIN%/}"

if [ -z "$DOMAIN" ]; then
  echo "Error: domain cannot be empty." >&2
  exit 1
fi

ENV_FILE="docker/.env"
if [ -f "$ENV_FILE" ]; then
  echo "Refusing to overwrite existing $ENV_FILE. Back it up or remove it first." >&2
  exit 1
fi

b64url() {
  openssl base64 -e -A | tr '+/' '-_' | tr -d '='
}

sign_jwt() {
  local role="$1"
  local secret="$2"
  local iat exp header payload sig
  iat="$(date +%s)"
  exp="$((iat + 315360000))" # 10 years
  header="$(printf '{"alg":"HS256","typ":"JWT"}' | b64url)"
  payload="$(printf '{"role":"%s","iss":"supabase","iat":%s,"exp":%s}' "$role" "$iat" "$exp" | b64url)"
  sig="$(printf '%s.%s' "$header" "$payload" | openssl dgst -sha256 -hmac "$secret" -binary | b64url)"
  printf '%s.%s.%s' "$header" "$payload" "$sig"
}

POSTGRES_PASSWORD="$(openssl rand -hex 24)"
JWT_SECRET="$(openssl rand -hex 32)"
MINIO_ROOT_PASSWORD="$(openssl rand -hex 24)"
ANON_KEY="$(sign_jwt "anon" "$JWT_SECRET")"
SERVICE_ROLE_KEY="$(sign_jwt "service_role" "$JWT_SECRET")"

mkdir -p docker
cat > "$ENV_FILE" <<EOF
DOMAIN=${DOMAIN}
HOST_IP=${DOMAIN}
READEST_IMAGE=ghcr.io/tuoni7803-ai/readest:latest

SUPABASE_PUBLIC_URL=https://${DOMAIN}
S3_PUBLIC_ENDPOINT=https://${DOMAIN}
API_EXTERNAL_URL=https://${DOMAIN}
SITE_URL=https://${DOMAIN}
ADDITIONAL_REDIRECT_URLS=https://${DOMAIN}/**,readest://**,com.bilingify.readest://**

POSTGRES_PASSWORD=${POSTGRES_PASSWORD}
POSTGRES_HOST=db
POSTGRES_PORT=5432
POSTGRES_DB=postgres

JWT_EXPIRY=3600
JWT_SECRET=${JWT_SECRET}
ANON_KEY=${ANON_KEY}
SERVICE_ROLE_KEY=${SERVICE_ROLE_KEY}

KONG_HTTP_PORT=8000
PGRST_DB_SCHEMAS=public,graphql_public

# Flip DISABLE_SIGNUP=true after creating your personal account(s)
DISABLE_SIGNUP=false
ENABLE_EMAIL_SIGNUP=true
ENABLE_EMAIL_AUTOCONFIRM=true
ENABLE_ANONYMOUS_USERS=false
SMTP_HOST=
SMTP_PORT=587
SMTP_USER=
SMTP_PASS=
SMTP_ADMIN_EMAIL=admin@${DOMAIN}
SMTP_SENDER_NAME=Readest

OBJECT_STORAGE_TYPE=s3
MINIO_ROOT_USER=minioadmin
MINIO_ROOT_PASSWORD=${MINIO_ROOT_PASSWORD}
S3_BUCKET_NAME=readest-files

SELF_HOSTED=true
READEST_TRUSTED_PRIVATE_HOSTS=
# 50 GB storage quota & 500K daily translation quota
STORAGE_FIXED_QUOTA=53687091200
TRANSLATION_FIXED_QUOTA=500000
FONT_BASE_URL=
EOF

chmod 600 "$ENV_FILE"
echo ""
echo "Created $ENV_FILE successfully!"
echo ""
echo "Save these 3 values into your GitHub Repo Secrets for client builds:"
echo "  NEXT_PUBLIC_SUPABASE_URL      = https://${DOMAIN}"
echo "  NEXT_PUBLIC_SUPABASE_ANON_KEY = ${ANON_KEY}"
echo "  NEXT_PUBLIC_API_BASE_URL      = https://${DOMAIN}"
