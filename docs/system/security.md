# Security

Security is built into every layer of Nixbook.

| Layer           | Feature                                          | Module / where                            |
| --------------- | ------------------------------------------------ | ----------------------------------------- |
| Firmware & boot | UEFI Secure Boot, automatic key enrolment        | [`lanzaboote`](/installation/secure-boot) |
| Boot            | Kernel command-line editor disabled, silent boot | `core`                                    |
| Disk            | LUKS full-disk encryption on LVM                 | [installer](/installation/iso)            |
| Kernel          | Hardening sysctls and boot parameters            | [`core`](./core#kernel-hardening)         |
| Authentication  | U2F security keys, fingerprint, GNOME Keyring    | `core`, [`greetd`](/desktop/login)        |
| Secrets         | Age-encrypted secrets                            | agenix                                    |
| Network         | Deny-by-default nftables firewall                | `firewall`                                |
| Trust           | Organisation CA certificates                     | `caCertificates`                          |

## Secure Boot

See the dedicated page: [Secure Boot](/installation/secure-boot).

## Disk encryption

The installer optionally sets up **LUKS** under LVM. The installer adds the LUKS device into the generated hardware configuration, since `nixos-generate-config` cannot see a LUKS container below LVM. LUKS is strongly recommended together with Secure Boot, whose signing keys are stored on disk.

## Security keys and fingerprints

- **U2F / FIDO2** (YubiKey…) works for login, sudo, greetd and the lock screens. pam_u2f sends a _"Touch your security key"_ cue, which tuigreet, sudo and the nixbook-shell lock and login screens display.
- **Fingerprint** login through fprintd.
- **SSH with a YubiKey**: either GPG authentication subkeys on the smart card (GnuPG agent with SSH support), or FIDO2 `ed25519-sk` / `ecdsa-sk` keys.
- Some profiles lock the session when the security key is removed.

## Secrets with agenix

[agenix](https://github.com/ryantm/agenix) is imported both system-wide and into Home Manager. Secrets are age-encrypted files committed to the repository and decrypted at activation with the machine's or user's key. The devenv shell provides `ragenix` to create and re-key them.

## Firewall

`customNixOSModules.firewall` (off by default) enables the NixOS stateful firewall with a **deny-by-default** inbound policy:

```nix
customNixOSModules.firewall = {
  enable = true;
  allowedTCPPorts = [ 22 ];
  allowedUDPPorts = [ 51820 ]; # WireGuard
};
```

Incoming connections are **dropped** (not rejected, to avoid leaking topology) unless listed, refused attempts are logged to the journal, and outbound traffic is unrestricted. Tailscale's interface is trusted by the [Tailscale module](./networking#tailscale).

## CA certificates

`customNixOSModules.caCertificates.<org>.enable` adds an organisation's internal CA to the system trust store (and to `/etc/ssl/certs/<org>-ca.crt`), so curl, Git, browsers and container tools trust internal HTTPS endpoints. Browsers keep their own trust settings, so the CAs turned on here also go to them through their enterprise policies: Zen (`zenBrowserConfig`) and Firefox get `Certificates.Install` (added to the profile at each start; a CA turned off stays in a profile that has it until removed in Settings > Privacy & Security > View Certificates), Chrome and Chromium get `CACertificates` (`/etc/opt/chrome/policies/managed/` and `/etc/chromium/policies/managed/nixbook-ca-certificates.json`, unused when not installed; see `chrome://policy`). `rpcu` is the RPCU VPN CA 2027, which can only vouch for `*.rpcu.vpn` names:

| Option         | Certificate                        |
| -------------- | ---------------------------------- |
| `didactiklabs` | `assets/certs/didactiklabs-ca.crt` |
| `bealv`        | `assets/certs/bealv-ca.crt`        |
| `rpcu`         | `assets/certs/rpcu-ca.crt`         |
| `logicmg`      | `assets/certs/logicmg-ca.crt`      |

## Sandboxing AI agents

DAI's command line runs in Claude Code's bubblewrap sandbox (only the [allowed folders](/nixbook-shell/ai-assistant#what-dai-can-and-can-t-do), no systemd, D-Bus or compositor), and the [desktop control server](/nixbook-shell/desktop-agents#guardrails) refuses typing into terminals and password prompts.
