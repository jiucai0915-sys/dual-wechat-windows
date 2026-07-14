# Windows profile isolation notes

## Why this Skill uses another Windows account

Windows PowerShell supports starting a process with an alternate `PSCredential` and loading that account's user profile. A second standard local account therefore gives the second WeChat process a separate Windows profile and separate per-user application-data directories without modifying the WeChat executable.

This is the security boundary used by the Skill. It is stronger and easier to audit than timing-based repeated launches, and it avoids unsupported binary patching, DLL injection, mutex manipulation, and handle-closing utilities.

## Official Microsoft references

- [`Start-Process`](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/start-process?view=powershell-5.1) documents `-Credential` and `-LoadUserProfile`.
- [`New-LocalUser`](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.localaccounts/new-localuser?view=powershell-5.1) documents creation of a local account from a `SecureString` password.
- [`runas`](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2012-r2-and-2012/cc771525(v=ws.11)) provides a built-in manual diagnostic for launching a process as another account.
- [Windows Sandbox `.wsb` configuration](https://learn.microsoft.com/en-us/windows/security/application-security/application-isolation/windows-sandbox/windows-sandbox-configure-using-wsb-file) documents disposable sandbox configuration, mapped folders, networking, and logon commands.

## Limitations

- This workflow needs a classic signed desktop executable that both Windows users can read and execute. A current-user-only installation under `AppData` is intentionally rejected.
- A Microsoft Store packaged app does not use the same executable-launch workflow. Install the official desktop edition for all users when appropriate.
- Corporate policies may prohibit alternate credentials or local accounts. Respect those policies and involve the administrator.
- Process-owner verification may require an elevated diagnostic shell, depending on local WMI/CIM permissions. Visual confirmation alone does not prove profile isolation, but it can help distinguish a launch failure from an inspection-permission failure.
- Each WeChat account remains subject to WeChat's own terms, security checks, device limits, and login approval flow. This Skill does not bypass any of them.

## Optional Windows Sandbox fallback

Windows Sandbox can provide a disposable second Windows environment on supported Windows editions. Use it only when the user accepts that the environment and local app state are normally discarded on close.

If proposing Sandbox:

1. Verify the Windows edition supports it and that the feature is enabled.
2. Obtain the installer from the official WeChat source.
3. Map only the installer folder, preferably read-only.
4. Do not map chat-data folders, credentials, browser profiles, or the whole user profile.
5. Explain that networking is enabled by default and that mapped writable folders can expose host data.
6. Do not claim persistence unless a separately reviewed storage design is in place.

The local-account workflow remains the default because it preserves a persistent, auditable second Windows profile without redistributing or modifying WeChat.
