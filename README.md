# Clavarium install image

Made from your browser at https://clavarium.org/install-new.html (experimental).

## clavarium-install.img (phase 1)

A USB stick image that installs Ubuntu Server 26.04 and then Clavarium, with a
single question asked. Write it with Etcher, or with Rufus in **DD mode**.

    ./build.sh [--settings FILE] [--serial] [--out PATH]    # default /var/tmp/clavarium-install.img

The script installs what it needs with apt and checks the mini ISO: SHA256SUMS
signed with Ubuntu's CD image key, then its sum. You can run it again safely;
the mini ISO is cached in /var/tmp/clav-img/dl. `--serial` also puts the console
on the serial port (for test VMs only).

## Image layout (GPT, plus the ISO's hybrid MBR)

| # | Content | Size |
|---|---------|------|
| 1 | ISO9660: the mini ISO 26.04.1, with its own boot loader; menu and initrd changed | 117 MiB |
| 2 | EFI system partition, the mini ISO's | 5 MiB |
| 3 | FAT12 **CLAVARIUM**: `clavarium/settings.json` (Windows, macOS and Linux read it) | 2 MiB |
| 4 | FAT **CIDATA**: the fixed autoinstall (cloud-init NoCloud finds it by its label) | 4 MiB |

## The settings: where and how

- **File:** `clavarium/settings.json` on the CLAVARIUM partition. It is JSON that
  follows `settings-v1.schema.json` (`$id` https://clavarium.org/install/settings-v1.json,
  `"version": 1`). The same file is meant for Clavarium's installer later
  (`install.sh --config FILE`).
- **Offset:** byte **127684096** of the image. The build prints it and writes it
  to `<image>.settings-offset`. It stays the same as long as the mini ISO and
  the layout do not change.
- **Size:** exactly **4096 bytes**: the JSON, then spaces up to 4096 (JSON allows
  trailing whitespace). A page patches the image by writing its JSON, padded the
  same way, at that offset. The file size does not change, so the FAT stays
  valid. The file can also be edited on the stick itself.
- **Reading:** `cidata/clavarium/settings.py`, with python3, `json` and checks
  written by hand from the schema. The file is never sourced or evaluated.
  Errors name the key (« clé « canal » : une de latest, beta, next ») or the
  line and column (« ligne 3, colonne 12 : JSON invalide »). Unknown keys are
  refused.

| key | value | default |
|-----|-------|---------|
| `version` | `1` (required) | |
| `nom` | name of the instance: letters, digits, spaces, `.`, `-`; 30 at most. Also gives the machine name | "" (machine: clavarium) |
| `domaine` | e.g. `clav.example.com`. **Empty = local mode** | "" |
| `operateurs` | list of e-mails; at least one with a domain. The first is the administrator | [] |
| `fuseau` | e.g. `Europe/Paris` | `Europe/Paris` |
| `canal` | `latest`, `beta` or `next` | `latest` |
| `relais` | needs a domain. Either the relay machine (name or IPv4), when this machine sets the relay up and becomes its principal; or the principal's domain, when this machine joins with a code | "" |
| `compte_relais` | SSH account with sudo on the relay machine (principal only) | "" (root) |
| `cle_ssh` | one public key line | "": no SSH server |
| `langue` | e.g. `fr_FR.UTF-8` | `fr_FR.UTF-8` |
| `clavier` | layout, e.g. `fr` | `fr` |

The settings are checked at build time and by the installer, before any disk
is touched. The boot stage before the question has no JSON reader. It only
checks that the file is there and starts with `{`.

## What happens at boot

1. **GRUB** has one entry, chosen after 5 s: the mini ISO kernel with `iso-chooser-menu`.
2. **Initramfs, step 1.** `initrd/30mini-iso-menu` replaces the mini ISO's menu.
   It is added to the mini ISO's initrd as one more archive.
   - It checks that the settings file is there.
   - It looks for internal disks. Removable disks, USB disks, SD cards and the
     stick itself are left out.
     - None: it stops with « Aucun disque interne trouvé ».
     - Several: it lists them and stops: « Plusieurs disques internes trouvés … Débranchez les autres ».
   - **The one question**, for example « Effacer Samsung SSD 870 EVO 512 Go
     (Windows et tout son contenu) ? ». You must type `oui` or `yes`; anything else stops
     and erases nothing.
   - Then it picks the newest Ubuntu Server 26.04 ISO from releases.ubuntu.com
     (the release stream, with its sha256) and reserves RAM for it.
3. **Initramfs, step 2.** It downloads the ISO into RAM and checks it. It then
   boots it with `autoinstall ds=nocloud` and the confirmed disk's size added.
   The mini ISO itself drops every extra boot parameter at this point.
4. **The Ubuntu installer (subiquity)** finds the autoinstall on CIDATA by its label.
   - Its early command (`cidata/clavarium/gen-autoinstall.sh`) checks the
     settings and the disk again: exactly one internal disk, of the confirmed size.
   - It writes `/autoinstall.yaml` (the installer reads it again):
     - minimal server, on the whole disk;
     - DHCP on cable (`e*`) and USB tethering (`usb*`), no Wi-Fi;
     - the locale, keyboard and timezone from the settings;
     - user `operateur` with a random password (log in with the SSH key);
     - the first-boot service.
   - Until then, the fixed config matches no disk: if this step fails, the
     installer stops and does not choose a disk itself.
5. **First boot.** `clavarium-firstboot.service` shows its progress on the
   console (« environ 45 min en tout, ne débranchez pas »). It runs
   `curl -fsSL https://clavarium.org/install.sh | bash -s -- --channel C --name N`,
   which always installs in local mode. Then, depending on the settings:
   - **no domain:** nothing more. The address is http://127.0.0.1:7717, on
     that machine only;
   - **domain, no relay:** `clavarium online --port --domain D --admin FIRST_OPERATOR`;
   - **domain + relay:** it asks « Tapez maintenant le code d'invitation (8 caractères) ».
     - With a code, `relais` is the principal's domain. It runs
       `clavarium online --relay PRINCIPAL --domain D --admin FIRST_OPERATOR --join CODE`.
     - With Enter and no code, `relais` is the relay machine and this machine
       sets it up and becomes its principal. It runs
       `clavarium online --relay R [--relay-user U] --domain D --admin FIRST_OPERATOR`.
       That command shows the setup key, which goes on the relay account, and
       asks to confirm the relay's fingerprint.
     - It asks again until it works.

   It prints the address. If it fails, the next boot tries again. Log:
   `/var/log/clavarium-firstboot.log`.

## Known limits (phase 1)

- **RAM:** the 26.04.1 server ISO (2.93 GB) is held in RAM above 4 GiB. It
  needs about 5 GB in a VM and, in practice, 6 GB or more on a PC.
- **Operators:** `clavarium online` takes one `--admin`. Extra operators are
  printed at the end, to add in Settings.
- **Local mode** answers on 127.0.0.1 only, so the machine's own screen has no
  browser to open it. It is meant for trying Clavarium out.
- **Boot order:** if the firmware boots the stick again after the install, the
  question comes back. Answering anything other than `oui` or `yes` is safe.
- **Clavarium 0.3.1, `clavarium online`:** in the relay test, J joined and went
  online, then the command crashed while waiting for the certificate. `sys.run`
  in deploy/online.mjs writes to a child's stdin with no error handler, so an
  `openssl` that exits early kills it with EPIPE. The first-boot script now
  counts "server mode for this domain" as done: on a rerun or a reboot it skips
  the installer and prints the address.

## Files

- `build.sh`: builds the image
- `pieces.sh`: cuts it into pieces under 100 MB and writes `manifest.json` (sizes, SHA-256, settings offset)
- `initrd/30mini-iso-menu`: the replaced initramfs step
- `settings-v1.schema.json`: the settings' JSON Schema (copied onto the stick by the build)
- `cidata/`: `user-data`, `meta-data`, and `clavarium/` (settings reader, autoinstall generator, first-boot script and unit)
- `site/index.html`: sends visitors of the Pages address to clavarium.org
- `.github/workflows/pages.yml`: builds the image on each push to main and serves the pieces on GitHub Pages,
  where the install page on clavarium.org reads them, checks the SHA-256 and writes your settings in, in your browser.
