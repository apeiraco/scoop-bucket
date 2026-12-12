Function Merge-FolderData {
    param([string]$Source, [string]$Destination)

    $ErrorActionPreference = 'Stop'
    foreach ($item in Get-ChildItem -LiteralPath $Source -Force) {
        $path = Join-Path $Destination $item.Name
        $existing = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            ($existing -and ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
            throw "Cannot migrate a nested link: $path"
        }
        if ($existing -and ($item.PSIsContainer -ne $existing.PSIsContainer)) {
            throw "File and directory conflict: $path"
        }
        if ($item.PSIsContainer) {
            if (!$existing) {
                New-Item -Path $path -ItemType Directory | Out-Null
            }
            Merge-FolderData -Source $item.FullName -Destination $path
        } else {
            if ($existing) {
                # Keep the active profile at its original relative path and preserve the previous copy.
                $backup = "$path.$([guid]::NewGuid()).bak"
                Move-Item -LiteralPath $path -Destination $backup
            }
            try {
                Move-Item -LiteralPath $item.FullName -Destination $path
            } catch {
                if ($existing -and !(Test-Path -LiteralPath $path)) {
                    Move-Item -LiteralPath $backup -Destination $path
                }
                throw
            }
            if ($existing) {
                Write-Warning "Previous persisted file saved as '$backup'."
            }
        }
    }
    # Fail if anything was left behind or created during migration.
    [IO.Directory]::Delete($Source)
}

Function Set-FolderLink {
    param(
        [string]$TargetDir,
        [string]$JunctionDir,
        [bool]$Verbose = $false
    )
    $ErrorActionPreference = 'Stop'
    if ($Verbose) {
        Write-Host "[Portable Mode] Prepare link '$JunctionDir' -> '$TargetDir'."
    }
    if (-not (Test-Path $TargetDir)) {
        New-Item -Path $TargetDir -ItemType Directory -Force | Out-Null
        if ($Verbose) {
            Write-Host "[Portable Mode] Created persist directory '$TargetDir'."
        }
    }
    $linkType = (Get-Item -LiteralPath $JunctionDir -Force -ErrorAction SilentlyContinue).LinkType
    if (Test-Path -LiteralPath $JunctionDir) {
        if ($linkType -eq 'Junction' -or $linkType -eq 'SymbolicLink') {
            # if target equals to $TargetDir, skip to remove
            if ((Get-Item -LiteralPath $JunctionDir -Force).Target -eq $TargetDir) {
                if ($Verbose) {
                    Write-Host "[Portable Mode] Skip '$JunctionDir' (already linked)."
                }
                return
            }
            if ($Verbose) {
                Write-Host "[Portable Mode] Replace existing link '$JunctionDir'."
            }
            # Remove only the link without prompting in Windows PowerShell 5.1.
            [System.IO.Directory]::Delete($JunctionDir)
        } else {
            if ($Verbose) {
                Write-Host "[Portable Mode] Move user data '$JunctionDir' -> '$TargetDir'."
            }
            Merge-FolderData -Source $JunctionDir -Destination $TargetDir
        }
    }
    $ParentDir = Split-Path $JunctionDir -Parent
    if (-not (Test-Path $ParentDir)) {
        New-Item -Path $ParentDir -ItemType Directory -Force | Out-Null
        if ($Verbose) {
            Write-Host "[Portable Mode] Created parent directory '$ParentDir'."
        }
    }
    try {
        New-Item "$JunctionDir" -ItemType Junction -Target "$TargetDir" -ErrorAction Stop | Out-Null
        if ($Verbose) {
            Write-Host "[Portable Mode] Created junction '$JunctionDir' -> '$TargetDir'."
        }
    } catch {
        New-Item "$JunctionDir" -ItemType SymbolicLink -Target "$TargetDir" -ErrorAction Stop | Out-Null
        if ($Verbose) {
            Write-Host "[Portable Mode] Created symbolic link '$JunctionDir' -> '$TargetDir'."
        }
    }
}

Function Remove-FolderLink {
    param(
        [string]$JunctionDir,
        [string]$TargetDir,
        [bool]$Verbose = $false
    )
    if ($Verbose) {
        Write-Host "[Portable Mode] Check link '$JunctionDir' -> '$TargetDir'."
    }
    $linkType = (Get-Item -Path $JunctionDir -ErrorAction SilentlyContinue).LinkType
    if (Test-Path $JunctionDir) {
        # only remove junction to $TargetDir
        if ($linkType -eq 'Junction' -or $linkType -eq 'SymbolicLink') {
            if ((Get-Item -Path $JunctionDir).Target -eq $TargetDir) {
                # Remove only the link without prompting in Windows PowerShell 5.1.
                [System.IO.Directory]::Delete($JunctionDir)
                if ($Verbose) {
                    Write-Host "[Portable Mode] Removed link '$JunctionDir'."
                }
            } elseif ($Verbose) {
                Write-Host "[Portable Mode] Skip '$JunctionDir' (target mismatch)."
            }
        } elseif ($Verbose) {
            Write-Host "[Portable Mode] Skip '$JunctionDir' (not a link)."
        }
    } elseif ($Verbose) {
        Write-Host "[Portable Mode] Skip '$JunctionDir' (path not found)."
    }
}

Function Set-FilesPresent {
    param(
        [string]$BaseDir,
        # array of relative paths,
        [Array]$RelativePaths
    )
    if (-not (Test-Path $BaseDir)) {
        New-Item -Path $BaseDir -ItemType Directory -Force | Out-Null
    }
    foreach ($relativePath in $RelativePaths) {
        $targetPath = Join-Path $BaseDir $relativePath
        $parentDir = Split-Path $targetPath -Parent
        if (-not (Test-Path $parentDir)) {
            New-Item -Path $parentDir -ItemType Directory -Force | Out-Null
        }
        if (-not (Test-Path $targetPath)) {
            New-Item -Path $targetPath -ItemType File | Out-Null
        }
    }
}

Function Set-FoldersPresent {
    param(
        [string]$BaseDir,
        # array of relative paths,
        [Array]$RelativePaths
    )
    foreach ($relativePath in $RelativePaths) {
        $targetPath = Join-Path $BaseDir $relativePath
        if (-not (Test-Path $targetPath)) {
            New-Item -Path $targetPath -ItemType Directory -Force | Out-Null
        }
    }
}
