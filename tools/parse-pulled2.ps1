$src = 'c:\Users\Administrator\Desktop\软件项目\新开发2.0版本\temp_20261122_01\掌机实际配置\all-files.txt'
$dstDir = 'c:\Users\Administrator\Desktop\软件项目\新开发2.0版本\temp_20261122_01\掌机实际配置'
$lines = Get-Content $src -Encoding UTF8
$currentFile = $null
$buf = @()
foreach ($line in $lines) {
    if ($line -match '^=====FILE: (.+)=====$') {
        if ($currentFile) { [System.IO.File]::WriteAllLines((Join-Path $dstDir $currentFile), $buf, [System.Text.Encoding]::UTF8) }
        $currentFile = $Matches[1]
        $buf = @()
    } elseif ($line -match '^=====END: (.+)=====$') {
        if ($currentFile) { [System.IO.File]::WriteAllLines((Join-Path $dstDir $currentFile), $buf, [System.Text.Encoding]::UTF8) }
        $currentFile = $null
        $buf = @()
    } elseif ($currentFile) {
        $buf += $line
    }
}
Write-Host 'Done:'
Get-ChildItem $dstDir -File | Where-Object { $_.Name -notmatch '^(all-files.txt|pull.log)$' } | Format-Table Name,Length -AutoSize
