# Build and install

The hardened driver has not been built or run yet. Treat the first build as a test.

## 1. Get the source

```powershell
pwsh ./setup.ps1
```

This fetches Microsoft's sample at one exact commit, checks every file against `sample.sha256`, and applies
`patches/` in order. Each patch starts with an explanation. `src/` is generated: to change the driver, change or
add a patch.

## 2. Build

You need the Windows Driver Kit, in one of these forms:

| Option | What it needs |
|---|---|
| GitHub Actions | Nothing on this PC. Push a branch and download the unsigned files from the run. |
| Enterprise WDK | A large ISO that is mounted, not installed. Microsoft says to run `LaunchBuildEnv.cmd` as administrator. |
| WDK | Visual Studio with "Desktop development with C++" and "Windows Driver Kit", then the SDK and WDK with the same build number. |
| WDK NuGet package | Visual Studio as above. The projects would also have to reference the package. |

In a build shell:

```cmd
cd src\bluetooth\bthecho
msbuild common\lib\bthecho.vcxproj /p:Configuration=Release /p:Platform=x64 /p:SignMode=Off
msbuild bthcli\sys\BthEchoSampleCli.vcxproj /p:Configuration=Release /p:Platform=x64 /p:SignMode=Off
```

The package is in a folder below `bthcli\sys\x64\Release\`: `L2capBridge.sys`, `L2capBridge.inf` and
`L2capBridge.cat`. The catalog holds the hashes of the other two, so do not change them after the build.

## 3. Sign

Windows loads a self-signed driver only in Test Mode, which needs Secure Boot off and lowers the security of the
whole PC. Turning it on (`bcdedit /set testsigning on`, then restart) is your decision; nothing here does it for you.

Sign on the PC that will use the driver, with a key that is made for this and then destroyed. Run in PowerShell as
administrator, in the package folder:

```powershell
$ErrorActionPreference = 'Stop'
$cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject 'CN=L2CAP Bridge (this PC)' `
    -CertStoreLocation Cert:\CurrentUser\My -KeyExportPolicy NonExportable -NotAfter (Get-Date).AddYears(10)
try {
    # Trust it first: the signature is only reported as valid if Windows trusts the certificate.
    Export-Certificate $cert -FilePath .\L2capBridge.cer | Out-Null
    foreach ($store in 'Root', 'TrustedPublisher') {
        Import-Certificate .\L2capBridge.cer -CertStoreLocation "Cert:\LocalMachine\$store" | Out-Null
    }
    $signed = Set-AuthenticodeSignature .\L2capBridge.cat -Certificate $cert -HashAlgorithm SHA256
    if ($signed.Status -ne 'Valid') { throw "Signing failed: $($signed.StatusMessage)" }
}
catch {
    foreach ($store in 'Root', 'TrustedPublisher') {
        Remove-Item "Cert:\LocalMachine\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue
    }
    throw
}
finally {
    # Also deletes the private key, so nothing else can ever be signed with it.
    Remove-Item "Cert:\CurrentUser\My\$($cert.Thumbprint)" -DeleteKey
}
```

Note the thumbprint. Uninstalling must remove exactly that certificate from both stores.

## 4. Install or upgrade

Quit every app that uses the AirPods driver, and connect the AirPods. As administrator:

```powershell
pnputil /add-driver .\L2capBridge.inf /install
pnputil /enum-devices /class Bluetooth /services /drivers
```

The AirPods AAP device must now show the service `L2capBridge`. If an older package from this project
(`BthEchoSampleCli.inf`) is installed, Windows prefers the one with the newer date. Keep a copy of the old one until
the new one works (`pnputil /export-driver oemNN.inf <folder>`), then remove it with
`pnputil /delete-driver oemNN.inf /uninstall`. The `NN` differs on every PC, so look it up by its original name.

To go back, delete the new package the same way and add the exported one again.
