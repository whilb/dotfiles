---
name: sops-yubikey
description: Keep secrets in git with SOPS + age, decrypted by a YubiKey (PIV PIN + touch). Use when adding, reading, moving or rotating a secret in a repo, wiring secrets into Ansible or scripts, setting this up on a new machine or repo, when a repo has a .sops.yaml or *.sops.yaml, or when sops/age/YubiKey decryption fails. Prefer this over Ansible Vault, plaintext vars or .env files.
---

# sops + age + YubiKey

`.sops.yaml` lists two recipients: the YubiKey and an offline recovery key. Either
one decrypts. Encrypting needs neither PIN nor touch; decrypting needs both.

| thing | where |
|---|---|
| YubiKey identity (a pointer, not a secret) | `~/.config/sops/age/keys.txt` |
| recovery key | password manager + paper, not on disk |
| secrets | `secrets/*.sops.yaml` in the repo |
| PIN wrapper | `scripts/age-plugin-yubikey`, linked into `~/.local/bin` |
| real plugin | `~/.local/libexec/age-plugin-yubikey` |

The PIV applet is separate from the OpenPGP one used for SSH/GPG: different keys,
PIN and retry counter.

## Rules for Claude

- Tell the user a PIN prompt and touch are coming before running anything that
  decrypts. An unexpected prompt should be cancelled, so don't cause one.
- Never print decrypted values. To check one, compare hashes or lengths.
- A wrong PIN burns a retry (3 by default, then PIV locks). If a decrypt fails on
  the PIN, stop and ask. Don't loop.
- No plaintext on disk and no secrets in argv: pipe them.
- Creating the PIV key is the user's job, in their own terminal.
- Don't delete the file key until the user says the recovery copy is saved and a
  YubiKey-only decrypt has passed.
- Encrypting a value doesn't clean git history. If it was ever committed, say so;
  don't push that history, and rotate the value if it was pushed.
- This skill lives in a public repo. No serials, recipients or hostnames in it.

## Day to day

```
sops secrets/secrets.sops.yaml                       # edit (user, in a terminal)
printf '"%s"' "$V" | sops set --value-stdin secrets/secrets.sops.yaml '["name"]'
sops unset secrets/secrets.sops.yaml '["name"]'
sops exec-env secrets/secrets.sops.yaml 'cmd'        # flat keys -> env vars
sops updatekeys secrets/secrets.sops.yaml            # after editing .sops.yaml
sops rotate -i secrets/secrets.sops.yaml             # new data key, e.g. after removing a recipient
```

All of these decrypt first. `--value-stdin` wants JSON, so use `jq -Rs .` or
`json.dumps` if the value could contain quotes or backslashes.

Encrypt a new file without a PIN, from a pipe:

```
producer | sops encrypt --filename-override secrets/x.sops.yaml \
  --input-type yaml --output-type yaml /dev/stdin > secrets/x.sops.yaml
```

Binary files: `--input-type binary --output-type json`, and the reverse to decrypt.

## New repo

```yaml
# .sops.yaml
creation_rules:
  - path_regex: \.sops\.yaml$
    age:
      - age1tagpq1...   # YubiKey (PIN + touch)
      - age1pq1...      # recovery key, kept offline
```

Reuse the recipients from an existing repo. The YubiKey's is also in the comments
of `keys.txt`. Then scan the working tree and history for the plaintext you
are replacing.

## Ansible

Use explicit lookups, not the `community.sops` vars plugin. If the plugin isn't
enabled, Ansible loads the `.sops.yaml` as ordinary vars and deploys `ENC[...]` as
the password. A lookup fails loudly, and only decrypts when used.

```yaml
db_password: "{{ lookup('env', 'db_password') or lookup('community.sops.sops', playbook_dir ~ '/secrets/secrets.sops.yaml', extract='[\"db_password\"]') }}"
```

Every lookup is a separate decrypt, so a real run wants `scripts/play`, copied next
to `site.yml`: it unlocks once and the `env` half does the rest. Needs
`ansible-galaxy collection install community.sops`.

## New machine

1. `scripts/setup.sh` (pinned versions, checksums verified).
2. Existing YubiKey: `age-plugin-yubikey --identity > ~/.config/sops/age/keys.txt`,
   `chmod 600` it. Done.
3. New YubiKey, run by the user in a terminal:

```
age-plugin-yubikey --generate --name NAME --pin-policy once --touch-policy cached > /tmp/yk.txt
```

   A factory PIN (123456) has to be changed here. If PIV is already used for
   something, check first. Add the new `age1tagpq1...` to `.sops.yaml`, then
   `sops updatekeys` with a key that still works.
4. No recovery key yet: `age-keygen -o FILE`, add its recipient, `updatekeys`, get
   it into the password manager, then follow the deletion rule above.

Prove the YubiKey works alone before removing anything:

```
XDG_CONFIG_HOME=$(mktemp -d) SOPS_AGE_KEY_FILE=/tmp/yk.txt \
  setsid -w sops decrypt FILE </dev/null | sha256sum
```

`XDG_CONFIG_HOME` matters: sops also reads the default `keys.txt`, so without it
the file key can answer and the test proves nothing.

## Lost YubiKey

Put the recovery key in `~/.config/sops/age/keys.txt`. Set up the new YubiKey, swap
the recipient in `.sops.yaml`, `updatekeys` and `rotate` every file, take the
recovery key off disk again. Rotate the secrets themselves if the PIN may be known.

## When it breaks

| symptom | cause |
|---|---|
| `age-plugin-tagpq: executable file not found` | missing symlink, run `scripts/setup.sh` |
| `A PIN is required` | real plugin is on PATH instead of the wrapper, or pinentry can't open a display |
| `no identity matched any of the recipients` | file isn't encrypted to this key: `updatekeys` |
| PIN asked every time | SSH/GPG used the key in between (expected), or wrapper bypassed |
| `Error in PCSC call`, sharing violation | scdaemon holds the card. The plugin evicts it; for other tools `gpgconf --kill scdaemon` |

Touch is cached for 15 seconds. Don't set `pcsc-shared` in scdaemon.conf: scdaemon
assumes it has the card to itself.

The wrapper exists because sops only prompts on `/dev/tty`, which Ansible and
Claude don't have. It answers the plugin's PIN request through pinentry, and hides
`SSH_AUTH_SOCK` from the plugin, which would otherwise wake gpg-agent and lose the PIN.
