function Invoke-Godot {
    param(
        [Parameter(Mandatory=$true)][string]$Godot,
        [Parameter(Mandatory=$true)][string[]]$Arguments,
        [Parameter(Mandatory=$true)][string]$Log
    )
    $parent = Split-Path -Parent $Log
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    $errorLog = "$Log.err"
    $process = Start-Process -FilePath $Godot -ArgumentList $Arguments -Wait -PassThru -NoNewWindow -RedirectStandardOutput $Log -RedirectStandardError $errorLog
    $content = (Get-Content $Log -Raw) + (Get-Content $errorLog -Raw)
    Set-Content -Path $Log -Value $content -Encoding utf8
    Remove-Item $errorLog -Force
    return $process.ExitCode
}
