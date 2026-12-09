# OliveConnect - replica set status + demo data counts (local development).
# Usage: powershell -ExecutionPolicy Bypass -File deploy\replica-status.ps1
$ErrorActionPreference = "Stop"

$mongosh = "C:\Users\marwe\AppData\Local\Programs\mongosh\mongosh.exe"
if (-not (Test-Path $mongosh)) {
    $cmd = Get-Command mongosh -ErrorAction SilentlyContinue
    if ($cmd) { $mongosh = $cmd.Source } else { throw "mongosh not found (install it or edit this script)" }
}

Write-Host "=== Replica set ==="
$rs = "try { const h=db.hello(); print('set='+(h.setName||'none')+' primary='+h.isWritablePrimary+' me='+(h.me||'?')); rs.status().members.forEach(m=>print('  - '+m.name+' -> '+m.stateStr)); } catch(e){ print('not a replica set: '+e.codeName); }"
& $mongosh --quiet --eval $rs

Write-Host ""
Write-Host "=== Demo data (oliveconnect) ==="
$counts = "const d=db.getSiblingDB('oliveconnect'); ['users','orchards','harvests','tours','alerts','notifications'].forEach(c=>print('  '+c+': '+d.getCollection(c).countDocuments()));"
& $mongosh --quiet --eval $counts

Write-Host ""
Write-Host "=== Collections ==="
$cols = "db.getSiblingDB('oliveconnect').getCollectionNames().sort().forEach(c=>print('  - '+c));"
& $mongosh --quiet --eval $cols
