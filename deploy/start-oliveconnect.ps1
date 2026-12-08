# OliveConnect - start the full stack (MongoDB + backend + nginx)
$ErrorActionPreference = "Stop"
$root = "C:\Users\marwe\OliveConnect"
$java = "C:\Users\marwe\tools\jdk21\jdk-21.0.13.1+2"

Write-Host "1/3 MongoDB on 27017..."
$mongoUp = Test-NetConnection -ComputerName 127.0.0.1 -Port 27017 -InformationLevel Quiet -WarningAction SilentlyContinue
if (-not $mongoUp) {
    Start-Process "C:\Program Files\MongoDB\Server\8.3\bin\mongod.exe" `
        -ArgumentList '--dbpath', "$root\.localdb\data", '--logpath', "$root\.localdb\log\mongod.log", '--bind_ip', '127.0.0.1', '--port', '27017' `
        -WindowStyle Hidden
    Start-Sleep -Seconds 8
}
Write-Host "   MongoDB: up"

Write-Host "2/3 Backend on 8082..."
$env:JAVA_HOME = $java
$env:SERVER_PORT = "8082"
$env:SPRING_PROFILES_ACTIVE = "dev"
$env:APP_CORS_ALLOWED_ORIGINS = "http://localhost:8088,http://127.0.0.1:8088,http://localhost:4200,http://127.0.0.1:4200"
Start-Process "$java\bin\java.exe" -ArgumentList '-jar', "$root\backend\target\oliveconnect.jar" `
    -WorkingDirectory "$root\backend" -WindowStyle Hidden
Start-Sleep -Seconds 30
Write-Host "   Backend: http://localhost:8082"

Write-Host "3/3 Nginx on 8088..."
Start-Process "C:\nginx\nginx.exe" -ArgumentList '-p', "$root\deploy", '-c', 'oliveconnect-nginx.conf' `
    -WorkingDirectory "C:\nginx" -WindowStyle Hidden
Start-Sleep -Seconds 4

Write-Host ""
Write-Host "OliveConnect: http://localhost:8088"
Write-Host "Logs:        $root\deploy\logs\"
