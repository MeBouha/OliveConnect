# OliveConnect - start the full stack (MongoDB + backend + nginx)
$ErrorActionPreference = "Stop"
$root = "C:\Users\marwe\OliveConnect"
$java = "C:\Users\marwe\tools\jdk21\jdk-21.0.13.1+2"

Write-Host "1/3 MongoDB on 27017 (replica set rs0)..."
$mongosh = "C:\Users\marwe\AppData\Local\Programs\mongosh\mongosh.exe"
if (-not (Test-Path $mongosh)) {
    $cmd = Get-Command mongosh -ErrorAction SilentlyContinue
    if ($cmd) { $mongosh = $cmd.Source } else { throw "mongosh not found (install it or edit this script)" }
}
$rsInit = "try { rs.status() } catch (e) { if (e.codeName === 'NotYetInitialized') { rs.initiate({_id:'rs0',members:[{_id:0,host:'127.0.0.1:27017'}]}) } else { print('replSet not enabled: '+e.codeName) } }"
$mongoUp = Test-NetConnection -ComputerName 127.0.0.1 -Port 27017 -InformationLevel Quiet -WarningAction SilentlyContinue
if (-not $mongoUp) {
    Start-Process "C:\Program Files\MongoDB\Server\8.3\bin\mongod.exe" `
        -ArgumentList '--dbpath', "$root\.localdb\data", '--logpath', "$root\.localdb\log\mongod.log", '--bind_ip', '127.0.0.1', '--port', '27017', '--replSet', 'rs0' `
        -RedirectStandardError "$root\.localdb\log\mongod.stderr.log" -WindowStyle Hidden
    for ($i = 0; $i -lt 30; $i++) {
        if (Test-NetConnection -ComputerName 127.0.0.1 -Port 27017 -InformationLevel Quiet -WarningAction SilentlyContinue) { break }
        Start-Sleep -Seconds 1
    }
    Start-Sleep -Seconds 2
}
# Initiate the single-node replica set once (idempotent) and wait for PRIMARY.
$initResult = (& $mongosh --quiet --eval $rsInit) 2>&1
if ("$initResult" -match "replSet not enabled") {
    throw "A mongod is already running on 27017 but not as a replica set. Stop it, then rerun this script (it will start with --replSet rs0)."
}
for ($i = 0; $i -lt 20; $i++) {
    $primary = (& $mongosh --quiet --eval "try { print(db.hello().isWritablePrimary) } catch (e) { print(false) }") 2>$null
    if ("$primary".Trim() -eq "true") { break }
    Start-Sleep -Seconds 1
}
Write-Host "   MongoDB: up (replica set rs0, member 127.0.0.1:27017)"

Write-Host "2/3 Backend on 8082..."
$env:JAVA_HOME = $java
$env:SERVER_PORT = "8082"
$env:SPRING_PROFILES_ACTIVE = "dev"
$env:APP_CORS_ALLOWED_ORIGINS = "http://localhost:8088,http://127.0.0.1:8088,http://localhost:4200,http://127.0.0.1:4200"
$env:SPRING_DATA_MONGODB_URI = "mongodb://127.0.0.1:27017/oliveconnect?replicaSet=rs0"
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
