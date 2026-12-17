# Crea tu llave de firma para publicar el APK. Se ejecuta UNA sola vez.
#
#   powershell -ExecutionPolicy Bypass -File android\crear_llave.ps1
#
# Guarda la llave fuera del proyecto y escribe android\key.properties, que git
# ignora. Respalda la llave y la contrasena: sin ellas no podras instalar
# actualizaciones encima de la app ya publicada.
#
# (Sin tildes a proposito: Windows PowerShell 5.1 las lee mal.)
param(
    [securestring]$Clave,
    [string]$Destino = (Join-Path $HOME 'llaves\finanzas.jks'),
    [string]$Propiedades = (Join-Path $PSScriptRoot 'key.properties')
)

$ErrorActionPreference = 'Stop'

if (Test-Path $Destino) {
    throw "Ya existe una llave en $Destino. No la sobrescribo: perderias la anterior."
}

$keytool = Join-Path $env:ProgramFiles 'Android\Android Studio\jbr\bin\keytool.exe'
if (-not (Test-Path $keytool)) {
    $keytool = (Get-Command keytool -ErrorAction Stop).Source
}

function ConvertTo-Texto([securestring]$segura) {
    [System.Net.NetworkCredential]::new('', $segura).Password
}

if (-not $Clave) {
    $Clave = Read-Host 'Contrasena para tu llave (minimo 8 caracteres)' -AsSecureString
    $repetida = Read-Host 'Repitela' -AsSecureString
    if ((ConvertTo-Texto $Clave) -cne (ConvertTo-Texto $repetida)) {
        throw 'Las contrasenas no coinciden.'
    }
}
$texto = ConvertTo-Texto $Clave
if ($texto.Length -lt 8 -or $texto -notmatch '^[\x21-\x7E]+$') {
    throw 'Usa al menos 8 caracteres, sin espacios, tildes ni la letra enie.'
}

New-Item -ItemType Directory -Force (Split-Path $Destino) | Out-Null

# La contrasena pasa por una variable de entorno, no por la linea de comandos.
$env:CLAVE_LLAVE = $texto
try {
    $ErrorActionPreference = 'Continue'  # keytool avisa por stderr
    & $keytool -genkeypair -keystore $Destino -storetype PKCS12 `
        -alias finanzas -keyalg RSA -keysize 4096 -validity 10000 `
        -dname 'CN=capizisaac' `
        -storepass:env CLAVE_LLAVE -keypass:env CLAVE_LLAVE
    $codigo = $LASTEXITCODE
} finally {
    Remove-Item Env:CLAVE_LLAVE
    $ErrorActionPreference = 'Stop'
}
if ($codigo -ne 0) { throw "keytool fallo (codigo $codigo)." }

$escapada = $texto.Replace('\', '\\')
$lineas = @(
    "storeFile=$($Destino.Replace('\', '/'))",
    "storePassword=$escapada",
    'keyAlias=finanzas',
    "keyPassword=$escapada"
)
[System.IO.File]::WriteAllLines($Propiedades, $lineas)

Write-Host ''
Write-Host "Listo. Llave: $Destino"
Write-Host 'Respaldala junto con la contrasena (por ejemplo, en una memoria USB).'
Write-Host 'Ahora compila con: flutter build apk --release'
