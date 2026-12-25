Describe 'GitHub release hash audit' -Skip:($PSVersionTable.PSVersion.Major -lt 7) {
    BeforeEach {
        $audit = Join-Path $PSScriptRoot 'check-github-hashes.ps1'
        $path = Join-Path $TestDrive 'sample.json'
        $base = 'https://github.com/Org/Repo/releases/download/v1.0'
        $old = '0' * 64
        $first = 'a' * 64
        $second = 'b' * 64
        Mock Invoke-RestMethod {
            @{ assets = @(
                @{ name = 'App+.zip'; state = 'uploaded'; digest = "sha256:$first" }
                @{ name = 'app+.zip'; state = 'uploaded'; digest = "sha256:$second" }
                @{ name = 'old.exe'; state = 'uploaded'; digest = $null }
            ) }
        }
    }

    It 'queries one tag once across architectures and edits only matching hashes' {
        $template = @"
{
    "architecture": {
        "64bit": {"url":"$base/App%2B.zip#/dl.7z","hash":"FIRST"},
        "32bit": {"url":"$base/app+.zip","hash":"SECOND"}
    },
    "notes": "$old"
}
"@
        [IO.File]::WriteAllText($path, $template.Replace('FIRST', $old).Replace('SECOND', $old))
        & $audit -Dir $TestDrive -Update
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
            $Uri -ceq 'https://api.github.com/repos/org/repo/releases/tags/v1.0'
        }
        $expected = $template.Replace('FIRST', $first).Replace('SECOND', $second)
        [IO.File]::ReadAllText($path) | Should -BeExactly $expected
    }

    It 'keeps array positions, skips missing digests and defaults to a dry run' {
        $json = @"
{"url":["$base/App+.zip","$base/old.exe","$base/app+.zip"],"hash":["sha256:$old","$old","$old"]}
"@
        [IO.File]::WriteAllText($path, $json)
        & $audit -Dir $TestDrive
        [IO.File]::ReadAllText($path) | Should -BeExactly $json
        & $audit -Dir $TestDrive -Update
        $result = Get-Content $path -Raw | ConvertFrom-Json
        ($result.hash -join ',') | Should -BeExactly "$first,$old,$second"
    }

    It 'ignores source archives, external downloads and deprecated packages' {
        @"
{"url":["https://github.com/org/repo/archive/v1.zip","https://example.org/file"],"hash":["$old","$old"]}
"@ | Set-Content $path
        @"
{"description":"DEPRECATED: legacy","url":"$base/App+.zip","hash":"$old"}
"@ | Set-Content (Join-Path $TestDrive 'legacy.json')
        & $audit -Dir $TestDrive -Update
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly
    }
}
