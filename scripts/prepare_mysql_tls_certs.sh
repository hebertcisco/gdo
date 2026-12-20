#!/usr/bin/env bash

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cert_dir="${1:-${repo_root}/test/e2e/mysql-tls}"

mkdir -p "${cert_dir}"

openssl req -x509 -newkey rsa:2048 -nodes -days 2 \
  -keyout "${cert_dir}/ca-key.pem" \
  -out "${cert_dir}/ca.pem" \
  -subj "/CN=GDO E2E Test CA"
openssl req -newkey rsa:2048 -nodes \
  -keyout "${cert_dir}/server-key.pem" \
  -out "${cert_dir}/server.csr" \
  -subj "/CN=localhost"
printf 'subjectAltName=DNS:localhost\nextendedKeyUsage=serverAuth\n' \
  > "${cert_dir}/server.ext"
openssl x509 -req -days 2 \
  -in "${cert_dir}/server.csr" \
  -CA "${cert_dir}/ca.pem" \
  -CAkey "${cert_dir}/ca-key.pem" -CAcreateserial \
  -out "${cert_dir}/server-cert.pem" \
  -extfile "${cert_dir}/server.ext"
openssl req -x509 -newkey rsa:2048 -nodes -days 2 \
  -keyout "${cert_dir}/invalid-ca-key.pem" \
  -out "${cert_dir}/invalid-ca.pem" \
  -subj "/CN=Untrusted GDO E2E CA"
chmod 644 "${cert_dir}"/*.pem
