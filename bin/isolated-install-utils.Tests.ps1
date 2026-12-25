BeforeAll {
    . "$PSScriptRoot\isolated-install-utils.ps1"
}

Describe 'Isolated installer extraction' {
    BeforeEach {
        $root = (New-Item -ItemType Directory -Path "$TestDrive\$([guid]::NewGuid())").FullName
        Set-Content -LiteralPath "$root\setup.exe" -Value 'test fixture'
        $options = @{
            Installer = "$root\setup.exe"
            Publisher = 'Example'
            GuestScript = '@echo off'
            RequiredFiles = @('main.exe')
            Destination = "$root\app"
        }
        Mock Get-AuthenticodeSignature {
            $cert = [pscustomobject]@{}
            $cert | Add-Member ScriptMethod GetNameInfo { 'Example' }
            [pscustomobject]@{ Status = 'Valid'; SignerCertificate = $cert }
        }
        Mock Invoke-InstallerSandbox { throw 'Sandbox unavailable' }
        Mock Invoke-InstallerSandboxie { throw 'Sandboxie unavailable' }
    }

    It 'rejects a publisher mismatch before starting either guest' {
        $options.Publisher = 'Other'
        { Expand-IsolatedInstaller @options } | Should -Throw '*signed by Other*'
        Should -Invoke Invoke-InstallerSandbox -Times 0
        Should -Invoke Invoke-InstallerSandboxie -Times 0
    }

    It 'prefers the sandbox and cleans staging files' {
        Mock Invoke-InstallerSandbox {
            New-Item "$OutputDir\app" -ItemType Directory | Out-Null
            Set-Content "$OutputDir\app\main.exe" 'ok'
            Set-Content "$OutputDir\complete" 'done'
        }
        Expand-IsolatedInstaller @options
        Get-Content "$root\app\main.exe" | Should -Be 'ok'
        Should -Invoke Invoke-InstallerSandboxie -Times 0
        Get-ChildItem $root -Force -Filter '.extract-*' | Should -BeNullOrEmpty
    }

    It 'uses a clean Sandboxie export after an incomplete sandbox run' {
        Mock Invoke-InstallerSandbox {
            New-Item "$OutputDir\app" -ItemType Directory | Out-Null
            Set-Content "$OutputDir\app\partial.exe" 'incomplete'
        }
        Mock Invoke-InstallerSandboxie {
            New-Item "$OutputDir\app" -ItemType Directory | Out-Null
            Set-Content "$OutputDir\app\main.exe" 'ok'
            Set-Content "$OutputDir\complete" 'done'
        }
        Expand-IsolatedInstaller @options
        Test-Path "$root\app\partial.exe" | Should -BeFalse
        Test-Path "$root\app\main.exe" | Should -BeTrue
    }

    It 'rejects incomplete payloads even with a completion marker' {
        Mock Invoke-InstallerSandboxie { Set-Content "$OutputDir\complete" 'done' }
        { Expand-IsolatedInstaller @options } | Should -Throw '*Missing exported file*'
        Test-Path "$root\app" | Should -BeFalse
    }

    It 'reports both failures without installing on the host' {
        { Expand-IsolatedInstaller @options } | Should -Throw '*Sandbox unavailable*Sandboxie unavailable*Enable Windows Sandbox*'
        Get-ChildItem $root -Force -Filter '.extract-*' | Should -BeNullOrEmpty
        Test-Path "$root\app" | Should -BeFalse
    }
}

Describe 'Desktop selection for Sandboxie over SSH' {
    It 'selects an active RDP session for the caller regardless of case' {
        $sessions = @(
            @{ Id = 1; State = 0; Domain = 'Elsewhere'; User = 'Alice' }
            @{ Id = 2; State = 4; Domain = 'Host'; User = 'Alice' }
            @{ Id = 5; State = 0; Domain = 'Host'; User = 'Alice'; Name = 'RDP-Tcp#1' }
        )
        Select-InstallerDesktop $sessions 'HOST\alice' | Should -Be 5
    }

    It 'selects the lowest active session ID deterministically' {
        $sessions = @(
            @{ Id = 9; State = 0; Domain = 'Host'; User = 'Alice' }
            @{ Id = 3; State = 0; Domain = 'Host'; User = 'Alice' }
        )
        Select-InstallerDesktop $sessions 'Host\Alice' | Should -Be 3
    }

    It 'rejects service, disconnected and other user sessions' {
        $sessions = @(
            @{ Id = 0; State = 0; Domain = 'Host'; User = 'Alice' }
            @{ Id = 1; State = 4; Domain = 'Host'; User = 'Alice' }
            @{ Id = 2; State = 0; Domain = 'Host'; User = 'Bob' }
        )
        { Select-InstallerDesktop $sessions 'Host\Alice' } | Should -Throw '*same Windows user*'
    }
}
