# duplicati-adm

__Duplicati version__: _`2.4.1.0`_

![GitHub license](https://img.shields.io/badge/license-GPL--3.0-%23fe7d37) ![GitHub last commit](https://img.shields.io/github/last-commit/EndMove/duplicati-adm)

[![Donate][link-icon-coffee]][link-paypal-me] [![Website][link-icon-website]][link-website]

[link-icon-coffee]: https://img.shields.io/badge/%E2%98%95-Buy%20me%20a%20cup%20of%20coffee-991481.svg
[link-paypal-me]: https://www.paypal.me/EndMove/2.5eur
[link-icon-website]: https://img.shields.io/badge/%F0%9F%92%BB-My%20Web%20Site-0078D4.svg
[link-website]: https://www.endmove.eu/

duplicati-adm is an application for ADM, the operating system of [ASUSTOR](https://www.asustor.com/) NAS.
It packages [Duplicati](https://github.com/duplicati/duplicati) for App Central under the package ID `duplicati-backup`.

## Requirements

- server with an x86-64 or arm64 architecture ;
- ADM (>=5.0.0) ;

## Installation

Download the `.apk` file for your NAS architecture from the [releases](https://github.com/EndMove/duplicati-adm/releases) of this repository.

Go to `APP Central >> Manage >> Manual Installation`.

Select the application `.apk` and follow the installation process. The ADM shortcut opens Duplicati on TCP port `3210`.

__:warning: This application is not an Android application !__

## Configuration folder

The application stores its databases and settings encryption key in `/volume1/.@plugins/AppCentral/.duplicati-backup-state`, beside the package directory on the installation volume.

Before an upgrade, the stopped service's configuration is saved to `.duplicati-backup-state.tar` on the same volume. The archive's `backup-info.txt` records the package version before the upgrade. Uninstalling leaves the live configuration and any existing archive in place. Reinstalling on that volume reuses the live configuration, or restores the archive if the live folder is missing.

## Configuration

1. Sign in to ADM as a local administrator. Open **File Explorer -> Home** (your personal folder), open `@Duplicati.txt` and copy the password. Each local administrator with a personal folder receives a private copy for first sign-in.
2. Open **Duplicati** from the ADM desktop and paste the password to sign in.
3. Open **Settings** in Duplicati, choose your own password and save it. After signing in with your new password, delete `@Duplicati.txt` from File Explorer.

## How to update Duplicati for ADM ?

Install the newer `duplicati-backup` APK over the installed version in App Central, or download it from GitHub Releases and use Manual Installation.

For maintainers: [prepare and build a release locally or with GitHub Actions](docs/releases.md).

## An issue or a request ?

You can report a problem, ask for help or request a change by following this [link](https://github.com/EndMove/duplicati-adm/issues/new). Remember that I maintain the ADM package, not Duplicati itself.
