BeforeAll {
    . "$PSScriptRoot\fs-utils.ps1"
}

Describe 'Folder junction lifecycle' {
    It 'restores the persisted log when the active log is locked' {
        $target = Join-Path $TestDrive 'persist-locked'
        $link = Join-Path $TestDrive 'active-locked'
        New-Item -Path "$target\logs", "$link\logs" -ItemType Directory -Force | Out-Null
        Set-Content -LiteralPath "$target\logs\moonlightweb.log" -Value 'previous'
        Set-Content -LiteralPath "$link\logs\moonlightweb.log" -Value 'current'
        $handle = [IO.File]::OpenRead("$link\logs\moonlightweb.log")
        try {
            { Set-FolderLink -JunctionDir $link -TargetDir $target } | Should -Throw
        } finally {
            $handle.Dispose()
        }
        Get-Content -LiteralPath "$target\logs\moonlightweb.log" | Should -Be 'previous'
        Get-Content -LiteralPath "$link\logs\moonlightweb.log" | Should -Be 'current'
    }

    It 'merges overlapping profiles and preserves both versions of a conflicting file' {
        $target = Join-Path $TestDrive 'persist-merge'
        $link = Join-Path $TestDrive 'active'
        New-Item -Path "$target\cert", "$link\cert" -ItemType Directory -Force | Out-Null
        Set-Content -LiteralPath "$target\cert\key.pem" -Value 'old'
        Set-Content -LiteralPath "$target\cert\keep.pem" -Value 'keep'
        Set-Content -LiteralPath "$link\cert\key.pem" -Value 'active'
        Set-Content -LiteralPath "$link\cert\[new].pem" -Value 'new'

        Set-FolderLink -JunctionDir $link -TargetDir $target
        Set-FolderLink -JunctionDir $link -TargetDir $target

        (Get-Item -LiteralPath $link).Target | Should -Be $target
        Get-Content -LiteralPath "$target\cert\key.pem" | Should -Be 'active'
        Get-Content -Path "$target\cert\key.pem.*.bak" | Should -Be 'old'
        Get-Content -LiteralPath "$target\cert\keep.pem" | Should -Be 'keep'
        Get-Content -LiteralPath "$target\cert\[new].pem" | Should -Be 'new'
    }

    It 'leaves the source intact when a file blocks a directory' {
        $target = Join-Path $TestDrive 'blocked'
        $link = Join-Path $TestDrive 'original'
        New-Item -Path $target, "$link\cert" -ItemType Directory -Force | Out-Null
        Set-Content -LiteralPath "$target\cert" -Value 'existing'
        Set-Content -LiteralPath "$link\cert\key.pem" -Value 'active'

        { Set-FolderLink -JunctionDir $link -TargetDir $target } | Should -Throw '*conflict*'

        Get-Content -LiteralPath "$target\cert" | Should -Be 'existing'
        Get-Content -LiteralPath "$link\cert\key.pem" | Should -Be 'active'
    }

    It 'removes a non-empty junction without prompting or deleting persisted data' {
        $target = Join-Path $TestDrive 'persist'
        $link = Join-Path $TestDrive 'appdata'
        New-Item -Path "$target\WebKit\LocalStorage" -ItemType Directory -Force | Out-Null
        Set-Content -LiteralPath "$target\WebKit\LocalStorage\keep.txt" -Value 'profile data'
        New-Item -Path $link -ItemType Junction -Target $target | Out-Null

        Remove-FolderLink -JunctionDir $link -TargetDir $target

        Test-Path -LiteralPath $link | Should -BeFalse
        Get-Content -LiteralPath "$target\WebKit\LocalStorage\keep.txt" | Should -Be 'profile data'
    }

    It 'replaces a non-empty junction without prompting or deleting its old target' {
        $oldTarget = Join-Path $TestDrive 'old-persist'
        $newTarget = Join-Path $TestDrive 'new-persist'
        $link = Join-Path $TestDrive 'relinked-appdata'
        New-Item -Path "$oldTarget\WebKit" -ItemType Directory -Force | Out-Null
        Set-Content -LiteralPath "$oldTarget\WebKit\keep.txt" -Value 'old profile data'
        New-Item -Path $link -ItemType Junction -Target $oldTarget | Out-Null

        Set-FolderLink -JunctionDir $link -TargetDir $newTarget

        (Get-Item -LiteralPath $link).Target | Should -Be $newTarget
        Get-Content -LiteralPath "$oldTarget\WebKit\keep.txt" | Should -Be 'old profile data'
    }
}
