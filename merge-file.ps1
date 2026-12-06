<#
.SYNOPSIS
    Merge every .md / .mdc file under .cursor into a single Markdown file.

.DESCRIPTION
    Order: commands -> rules -> skills -> anything else.
    Each file is written under a heading with its relative path and wrapped in a
    code fence. The fence is always longer than the longest backtick run inside
    the file, so files that contain ``` blocks do not break the output.

.EXAMPLE
    .\Merge-CursorFiles.ps1
    .\Merge-CursorFiles.ps1 -SourceDir ".cursor" -OutputFile "docs\cursor-bundle.md"
#>
param(
    [string]$SourceDir = ".cursor",
    [string]$OutputFile = "cursor-bundle.md",
    [string[]]$Extensions = @(".md", ".mdc")
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) {
    throw "Source directory not found: $SourceDir"
}

$root    = (Resolve-Path -LiteralPath $SourceDir).Path.TrimEnd('\', '/')
$rootName = Split-Path $root -Leaf
$outFull = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFile)
$order   = @("commands", "rules", "skills")

function Get-Fence([string]$Text) {
    $max = 2
    foreach ($m in [regex]::Matches($Text, '`+')) {
        if ($m.Length -gt $max) { $max = $m.Length }
    }
    return ('`' * ($max + 1))
}

function Get-RelPath($File) {
    $rel = $File.FullName.Substring($root.Length).TrimStart('\', '/')
    return ($rel -replace '\\', '/')
}

$files = Get-ChildItem -LiteralPath $root -Recurse -File |
    Where-Object {
        ($Extensions -contains $_.Extension.ToLower()) -and ($_.FullName -ne $outFull)
    } |
    Sort-Object `
        @{ Expression = {
            $top = ((Get-RelPath $_) -split '/')[0].ToLower()
            $i = [array]::IndexOf($order, $top)
            if ($i -lt 0) { 99 } else { $i }
        } }, `
        @{ Expression = { Get-RelPath $_ } }

if (-not $files) {
    throw "No files with extensions [$($Extensions -join ', ')] found in $root"
}

$utf8 = [System.Text.Encoding]::UTF8
$sb   = New-Object System.Text.StringBuilder

[void]$sb.AppendLine("# Bundle of $rootName")
[void]$sb.AppendLine()
[void]$sb.AppendLine("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  ")
[void]$sb.AppendLine("Files: $(@($files).Count)")
[void]$sb.AppendLine()
[void]$sb.AppendLine("## Table of contents")
[void]$sb.AppendLine()

$n = 1
foreach ($f in $files) {
    [void]$sb.AppendLine("$n. ``$rootName/$(Get-RelPath $f)``")
    $n++
}

foreach ($f in $files) {
    $rel     = Get-RelPath $f
    $content = [System.IO.File]::ReadAllText($f.FullName, $utf8).TrimEnd()
    $fence   = Get-Fence $content

    [void]$sb.AppendLine()
    [void]$sb.AppendLine("---")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine("## $rootName/$rel")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine("${fence}markdown")
    [void]$sb.AppendLine($content)
    [void]$sb.AppendLine($fence)
}

# UTF-8 without BOM
$noBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($outFull, $sb.ToString(), $noBom)

Write-Host "Merged $(@($files).Count) files -> $outFull" -ForegroundColor Green