#!/usr/bin/env bash
# Creates the Novrin Shield for Android release signing key. The owner runs this ONCE, on their own
# computer (adapted from novrin-kids).
# Usage: scripts/make-android-keystore.sh [keystore-path]   (default: ~/novrin-shield-release.jks)
# Needs keytool (comes with a JDK). Prompts for the password without echoing it; the password is
# passed to keytool through its environment and is never written to a file or printed.
# Prints the gh commands that store the key as GitHub Actions secrets (README, "Android release signing").
set -euo pipefail

repo=efunnuga-bamidele/novrin-shield
alias_name=novrin-shield
keystore=${1:-$HOME/novrin-shield-release.jks}

if ! command -v keytool >/dev/null 2>&1; then
  echo "error: keytool not found. Install a JDK (for example Temurin 17) and run this again." >&2
  exit 1
fi
if [ -e "$keystore" ]; then
  echo "error: $keystore already exists. Refusing to overwrite a signing key." >&2
  echo "A new key means phones cannot update to the next release without uninstalling first." >&2
  exit 1
fi
if [ ! -t 0 ]; then
  echo "error: run this in an interactive terminal (it prompts for a password)." >&2
  exit 1
fi

read -r -s -p "Keystore password (12+ characters): " NOVRIN_SHIELD_KS_PASS
echo
read -r -s -p "Repeat the password: " pass_again
echo
if [ "$NOVRIN_SHIELD_KS_PASS" != "$pass_again" ]; then
  echo "error: the passwords do not match." >&2
  exit 1
fi
unset pass_again
if [ "${#NOVRIN_SHIELD_KS_PASS}" -lt 12 ]; then
  echo "error: use at least 12 characters." >&2
  exit 1
fi
export NOVRIN_SHIELD_KS_PASS

umask 077
mkdir -p "$(dirname "$keystore")"
# PKCS12 keystores use one password for the store and the key, so ANDROID_KEY_PASSWORD is the same value.
keytool -genkeypair \
  -keystore "$keystore" -storetype PKCS12 \
  -alias "$alias_name" -keyalg RSA -keysize 4096 -validity 10950 \
  -dname "CN=Novrin Shield, O=BJTM Technologies" \
  -storepass:env NOVRIN_SHIELD_KS_PASS -keypass:env NOVRIN_SHIELD_KS_PASS
unset NOVRIN_SHIELD_KS_PASS

cat <<EOF

Created $keystore (RSA 4096, valid 30 years, alias "$alias_name").

Store the secrets in GitHub (needs the gh CLI, signed in). Each password command asks for the
value; type the password you just chose for both:

  base64 < "$keystore" | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64 -R $repo
  gh secret set ANDROID_KEYSTORE_PASSWORD -R $repo
  gh secret set ANDROID_KEY_ALIAS -R $repo --body $alias_name
  gh secret set ANDROID_KEY_PASSWORD -R $repo

BACK UP THE KEYSTORE AND ITS PASSWORD NOW, offline (for example a USB stick kept at home and a
written copy of the password). Do not put it in the repository or in cloud notes.
If the keystore or its password is lost, no update can be signed with the same key: everyone
would have to uninstall Novrin Shield and install the new release.
EOF
