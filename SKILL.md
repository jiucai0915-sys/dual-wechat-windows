---
name: dual-wechat-windows
description: Safely create, launch, troubleshoot, and verify two isolated WeChat instances on Windows by running the second signed desktop client under a separate standard local Windows account. Use when a user asks for Windows 微信双开、多开、two WeChat logins, an independent second WeChat profile, or help diagnosing why a second Windows WeChat instance will not start. Do not use this workflow to patch WeChat, inject DLLs, close mutex handles, bypass security controls, or store account passwords.
---

# Windows 双开微信

## Overview

Use a second standard Windows local account to give the second WeChat process an independent user profile and data directory. Keep the installed WeChat binary unchanged, request the secondary Windows password interactively, and verify that the running WeChat processes have two distinct Windows owners.

## Safety Rules

- Run only the unmodified, Authenticode-signed Windows desktop client.
- Never patch `Weixin.exe` or `WeChat.exe`, inject a DLL, kill a mutex/handle, disable antivirus, or weaken file ACLs.
- Never request a WeChat password. The scripts only prompt Windows for the secondary local-account password through `Get-Credential`.
- Never write the Windows password to a script, command line, file, log, or repository.
- Create the secondary account as a standard user; do not add it to Administrators.
- Stop when the executable is under the current user's `AppData`. Ask the user to install the official desktop client for all users under `Program Files`; do not copy the installation or change permissions automatically.
- On non-Windows hosts, prepare or inspect the Skill only. Do not claim that WeChat GUI startup was validated.

## Workflow

### 1. Confirm Preconditions

Require:

- Windows 10 or Windows 11.
- Windows PowerShell 5.1 or PowerShell 7+.
- The signed WeChat desktop client installed for all users, normally under `Program Files`.
- Administrator access once to create the secondary standard local account.
- A normal, non-elevated terminal for launching WeChat afterward.

If the user cannot create a local Windows account, explain that this workflow cannot provide the intended profile isolation. Do not silently switch to binary-patching or handle-closing techniques. Read [references/windows-isolation.md](references/windows-isolation.md) when explaining the design, limitations, or Windows Sandbox fallback.

### 2. Inspect Without Changing State

From the Skill directory, run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-DualWeChat.ps1 -InspectOnly
```

Review the returned path, Authenticode status, and installation scope. Continue only when `SignatureStatus` is `Valid` and `InstallScope` is `Machine`.

If automatic detection fails, locate the signed executable and pass it explicitly:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-DualWeChat.ps1 `
  -InspectOnly -WeChatPath "C:\Program Files\Tencent\Weixin\Weixin.exe"
```

Do not guess that an executable exists at an example path.

### 3. Create the Secondary Standard User Once

Open Windows Terminal or PowerShell as Administrator and run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\New-WeChatSecondaryUser.ps1 `
  -UserName WeChat2
```

The script prompts for a password as a `SecureString`, creates the account only when absent, and ensures membership in the built-in standard Users group. It does not add the account to Administrators.

Use `-WhatIf` first when the user requests a dry run. If the account already exists, do not replace it or reset its password without an explicit request.

### 4. Launch Both Instances

Return to a normal, non-elevated PowerShell window and run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-DualWeChat.ps1 `
  -SecondaryUser WeChat2
```

The script starts the primary client for the current Windows user, opens a secure credential prompt for `COMPUTERNAME\WeChat2`, then starts the same signed executable with the secondary account's profile loaded.

If the primary instance is already running, use:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-DualWeChat.ps1 `
  -SecondaryUser WeChat2 -SkipPrimary
```

For a domain or Microsoft-backed Windows identity, pass a fully qualified name such as `DOMAIN\user` or `user@example.com`. Prefer a dedicated local account for a predictable isolated profile.

### 5. Verify Isolation

Run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Test-DualWeChat.ps1 `
  -WaitSeconds 20 -RequireDistinctOwners
```

Treat verification as successful only when the result reports at least two distinct process owners. Merely counting processes is insufficient because one WeChat login can create helper processes.

Also ask the user to confirm both login windows are visible and each can sign in to a different WeChat account. Never automate QR-code scanning, credentials, or account login.

## Troubleshooting

- **Executable not found:** Ask the user for the actual signed desktop executable path, then rerun with `-WeChatPath`. Store-app-only installs may need the official desktop installer.
- **Per-user installation rejected:** Install the official desktop client for all users. Do not change ACLs on another user's profile.
- **Signature not valid:** Stop. Reinstall from the official WeChat source; do not add an insecure bypass.
- **Logon failure:** Confirm the secondary Windows username and password by signing into Windows once or running `runas /user:COMPUTERNAME\WeChat2 cmd`. Do not expose the password on the command line.
- **Only one process owner:** Sign out stale sessions, verify that the secondary account exists, and rerun from a non-elevated shell. Inspect error output before changing anything.
- **Profile initialization issue:** Sign into the `WeChat2` Windows account once, sign out, then retry so Windows completes profile initialization.
- **Corporate policy blocks alternate credentials:** Stop and involve the administrator. Do not bypass AppLocker, WDAC, endpoint protection, or group policy.

## Deliverable Standard

When reporting completion, distinguish these states explicitly:

- `Skill validated`: structure and script syntax checks passed.
- `Windows launch attempted`: the scripts ran on Windows and the credentialed process start returned without error.
- `Dual instance verified`: `Test-DualWeChat.ps1` found WeChat processes owned by two distinct Windows users and the user saw two login windows.

Never report `Dual instance verified` from macOS, Linux, a static parser, or a source-code review alone.

## Included Resources

- `scripts/New-WeChatSecondaryUser.ps1`: idempotently create the dedicated standard local account.
- `scripts/Start-DualWeChat.ps1`: detect, validate, inspect, and launch the primary and secondary clients.
- `scripts/Test-DualWeChat.ps1`: inspect process owners and require two distinct Windows identities.
- `references/windows-isolation.md`: design rationale, official Microsoft references, limitations, and fallback guidance.
