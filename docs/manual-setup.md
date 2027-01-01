# Manual Setup Checklist

One-time steps requiring Tailscale Admin Console clicks and storing OAuth credentials in Always Free OCI Vault (no secrets in `.env`).

## 1. Create a Tailscale Account & Enable MagicDNS + HTTPS

1. Sign up at https://login.tailscale.com/start on the **Personal (Free)** plan.
2. Install Tailscale on your **MacBook** and **Android** phone and sign both into the same tailnet (`<your-tailnet>.ts.net`).
3. Open **Tailscale Admin Console → DNS**:
   - Confirm **MagicDNS** is **enabled**.
   - Scroll to **HTTPS Certificates** and click **Enable HTTPS** (one-time Let's Encrypt terms click — no API toggle exists).

## 2. Define `tag:personal-prod` and Create an OAuth Client

1. **Ordering gotcha**: Tailscale requires any tag used by an `auth_keys`-scoped OAuth client to **already exist** in your policy file.
   - Open **Access Controls**, add this block inside `{ ... }`, and click **Save**:
     ```json
     "tagOwners": {
       "tag:personal-prod": ["autogroup:admin"]
     },
     ```
   - Perform a **hard refresh** (`Cmd+Shift+R`) so the Admin Console reloads the tag list.
2. Open **Settings → Trust credentials → Credential → OAuth client** and grant:
   - **DNS**: `Write`
   - **Auth Keys**: `Write` → select **`tag:personal-prod`**
   - **Policy File** *(optional)*: only needed if you later set `manage_acl = true`.
3. Copy the generated **Client ID** and **Client Secret** (`tskey-client-...`, shown once).

## 3. Store Secrets in Always Free OCI Vault (No `.env` Secrets)

Only **2 secrets** need to be entered manually (`obsidian-couchdb-password` is auto-generated):

| Secret Name (case-sensitive) | Value |
| :--- | :--- |
| `tailscale-oauth-client-id` | Tailscale OAuth Client ID |
| `tailscale-oauth-client-secret` | Tailscale OAuth Client Secret (`tskey-client-...`) |
| `obsidian-couchdb-password` | Auto-generated (leave unchanged unless rotating) |

Run interactively (hidden input; values go straight into OCI Vault—never `.env`, Git, shell history, or Terraform state):

```bash
make secrets-set
make secrets-status
```

*(Alternative via OCI Console UI: **Identity & Security → Vault → `arm-dev-vault` → Secrets → Create Secret**, encryption key **`arm-dev-secrets-key`**, Plain-Text format, using the exact secret names above.)*

## 4. Configure Non-Secret `.env`

In your gitignored non-secret [.env](../.env) (copied from [.env.example](../.env.example)), set:

- `TAILSCALE_FQDN=obsidian-sync.<your-tailnet>.ts.net`
- `OBSIDIAN_VAULT_PATH=/path/to/your/vault` (for `make backup`)

## 5. Provision Tailscale Auth Key, Join VM & Verify End-to-End

```bash
make tailscale-plan
make tailscale-apply
make deploy
make verify
```

`make tailscale-apply` loads OAuth credentials from OCI Vault into memory and mints a tagged (`tag:personal-prod`), preauthorized auth key. `make deploy` joins `arm-dev-vm` as `obsidian-sync`, enables `tailscale serve --bg 5984`, and `make verify` checks `tmpfs` runtime env, loopback binding, auth, CORS, public isolation, and live `https://obsidian-sync.<your-tailnet>.ts.net` TLS.

## 6. Inspect ACL Later (Optional)

If your credential has policy read scope (or an API token), inspect your current tailnet ACL with:

```bash
make tailscale-acl-show
```

Keep `manage_acl = false` in `terraform/tailscale/terraform.tfvars` until you merge any existing rules into [terraform/tailscale/policy.hujson](../terraform/tailscale/policy.hujson).

## 7. Save Your E2EE Passphrase

CouchDB credentials live in OCI Vault (retrieve anytime with `make couchdb-password`). Also save your Obsidian LiveSync **E2EE passphrase** (chosen in [client-setup.md](client-setup.md)) in your password manager — losing it makes remote CouchDB data undecryptable.
