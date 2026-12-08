# OliveConnect - stop nginx and the backend (leaves MongoDB running)
$root = "C:\Users\marwe\OliveConnect"

Write-Host "Stopping nginx..."
& "C:\nginx\nginx.exe" -p "$root\deploy" -c oliveconnect-nginx.conf -s stop 2>$null
Start-Sleep -Seconds 2

Write-Host "Stopping backend (java on 8082)..."
$conn = Get-NetTCPConnection -LocalPort 8082 -State Listen -ErrorAction SilentlyContinue
if ($conn) {
    Stop-Process -Id $conn.OwningProcess -Force -ErrorAction SilentlyContinue
}

Write-Host "Done. MongoDB left running on 27017."
