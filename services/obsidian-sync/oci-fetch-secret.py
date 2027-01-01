#!/opt/oci-sdk/bin/python3
"""Fetch a single secret value from OCI Vault using Instance Principal auth."""
import argparse
import base64
import sys
import time

import oci


def fetch_secret(vault_id: str, secret_name: str, retries: int = 8) -> str:
    last_err = None
    for attempt in range(1, retries + 1):
        try:
            signer = oci.auth.signers.InstancePrincipalsSecurityTokenSigner()
            client = oci.secrets.SecretsClient(config={}, signer=signer)
            resp = client.get_secret_bundle_by_name(
                secret_name=secret_name,
                vault_id=vault_id,
            )
            encoded = resp.data.secret_bundle_content.content
            return base64.b64decode(encoded).decode("utf-8")
        except Exception as exc:  # noqa: BLE001
            last_err = exc
            if attempt < retries:
                time.sleep(min(2 * attempt, 10))
    raise RuntimeError(
        f"Failed to fetch secret '{secret_name}' from vault '{vault_id}' "
        f"after {retries} attempts: {last_err}"
    )


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--vault-id", required=True)
    parser.add_argument("--secret-name", required=True)
    args = parser.parse_args()

    sys.stdout.write(fetch_secret(args.vault_id, args.secret_name))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
