#Requires -Version 7.0
[CmdletBinding()]
param(
    [string]$Dir = "$PSScriptRoot/../bucket",
    [switch]$Update
)

$ErrorActionPreference = 'Stop'
$headers = @{ Accept = 'application/vnd.github+json' }
if ($env:GITHUB_TOKEN) { $headers.Authorization = "Bearer $env:GITHUB_TOKEN" }
# Tags and asset names are case-sensitive, even though repository names are not.
$releases = [System.Collections.Generic.Dictionary[string, object]]::new()
$checked = $changed = $skipped = 0
$pattern = '^https://github\.com/(?<repo>[\w.-]+/[\w.-]+)/releases/download/(?<tag>[^/?#]+)/(?<asset>[^/?#]+)(?:[?#].*)?$'

foreach ($file in Get-ChildItem -LiteralPath $Dir -File -Filter '*.json') {
    $raw = [IO.File]::ReadAllText($file.FullName)
    $manifest = [Newtonsoft.Json.Linq.JObject]::Parse($raw)
    if ([string]$manifest['description'] -match '^(DEPRECATED|DISCONTINUED)\b') { continue }

    $edits = @()
    $targets = ,$manifest + @($manifest.SelectTokens('$.architecture.*'))
    foreach ($target in $targets) {
        if ($null -eq $target['url'] -or $null -eq $target['hash']) { continue }
        $urls = ,$target['url']
        $hashes = ,$target['hash']
        if ($target['url'] -is [Newtonsoft.Json.Linq.JArray]) { $urls = @($target['url']) }
        if ($target['hash'] -is [Newtonsoft.Json.Linq.JArray]) { $hashes = @($target['hash']) }
        if ($urls.Count -ne $hashes.Count) { throw "URL/hash count mismatch in $file" }

        for ($i = 0; $i -lt $urls.Count; $i++) {
            if ([string]$urls[$i] -notmatch $pattern) { continue }
            $repo = $Matches.repo.ToLowerInvariant()
            $tag = [uri]::UnescapeDataString($Matches.tag)
            $name = [uri]::UnescapeDataString($Matches.asset)
            $api = "https://api.github.com/repos/$repo/releases/tags/$([uri]::EscapeDataString($tag))"
            if (!$releases.ContainsKey($api)) {
                try {
                    $release = Invoke-RestMethod -Uri $api -Headers $headers -TimeoutSec 30
                    $releases[$api] = $release.assets
                } catch {
                    if ($_.Exception.Response.StatusCode -ne 404) { throw }
                    Write-Warning "Release not found: $repo $tag"
                    $releases[$api] = @()
                }
            }

            $assets = @($releases[$api] | Where-Object { $_.name -ceq $name -and $_.state -eq 'uploaded' })
            if ($assets.Count -ne 1 -or $assets[0].digest -notmatch '^sha256:([a-f0-9]{64})$') {
                Write-Warning "No unique SHA256 digest for $repo $tag $name"
                $skipped++
                continue
            }
            $digest = $Matches[1].ToLowerInvariant()
            $token = $hashes[$i]
            $old = [string]$token
            $checked++
            if ($old -eq $digest -or $old -eq "sha256:$digest") { continue }
            Write-Host "$($file.Name) $($token.Path): $old -> $digest"
            $changed++

            $edits += [pscustomobject]@{
                Line = $token.LineNumber - 1
                Start = $token.LinePosition - $old.Length - 1
                Old = $old
                Digest = $digest
            }
        }
    }
    if ($edits.Count -and $Update) {
        # Work backwards so a shorter replacement cannot shift another hash on the same line.
        $lines = $raw -split "\n"
        foreach ($edit in $edits | Sort-Object Start -Descending) {
            $line = $lines[$edit.Line]
            if ($line.Substring($edit.Start, $edit.Old.Length) -cne $edit.Old) { throw "Unexpected hash encoding in $file" }
            $lines[$edit.Line] = $line.Remove($edit.Start, $edit.Old.Length).Insert($edit.Start, $edit.Digest)
        }
        [IO.File]::WriteAllText($file.FullName, ($lines -join [char]10))
    }
}
Write-Host "GitHub releases: $($releases.Count), checked: $checked, mismatches: $changed, skipped: $skipped, update: $Update"
