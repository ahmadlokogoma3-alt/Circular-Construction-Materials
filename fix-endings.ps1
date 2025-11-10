$files = @(
    "C:\Users\PC\Desktop\November\Circular-Construction-Materials\contracts\material-passport.clar",
    "C:\Users\PC\Desktop\November\Circular-Construction-Materials\contracts\embodied-carbon-oracle.clar",
    "C:\Users\PC\Desktop\November\Circular-Construction-Materials\contracts\reuse-metrics.clar",
    "C:\Users\PC\Desktop\November\Circular-Construction-Materials\contracts\procurement-credits.clar",
    "C:\Users\PC\Desktop\November\Circular-Construction-Materials\contracts\deconstruction-bounties.clar"
)

foreach ($file in $files) {
    $text = [IO.File]::ReadAllText($file)
    $text = $text.Replace("`r`n", "`n")
    [IO.File]::WriteAllText($file, $text)
    Write-Host "Fixed: $file"
}
