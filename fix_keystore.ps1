# Fix keystore for release build
$androidDir = "C:\Users\arabi\Downloads\Opencode projects\arabinda_money\android"
$appDir = "C:\Users\arabi\Downloads\Opencode projects\arabinda_money\app"
$keystorePath = Join-Path $appDir "upload-keystore.jks"
$keyPropsPath = Join-Path $androidDir "key.properties"

# Generate new keystore
Write-Host "Generating release keystore..."
$password = "android"
Try {
    $result = & keytool -genkeypair `
        -alias upload `
        -keyalg RSA `
        -keysize 2048 `
        -validity 9125 `
        -storepass $password `
        -keypass $password `
        -dname "cn=dhan diary" `
        -keystore $keystorePath 2>&1
    Write-Host "Keystore generated successfully at $keystorePath"
}
Catch {
    Write-Host "ERROR generating keystore: $_"
    exit 1
}

# Update key.properties
Write-Host "Updating key.properties..."
Try {
    $props = @"
storePassword=$password
keyPassword=$password
keyAlias=upload
storeFile=../app/upload-keystore.jks
"@
    Set-Content -Path $keyPropsPath -Value $props -Encoding ASCII
    Write-Host "key.properties updated successfully"
}
Catch {
    Write-Host "ERROR updating key.properties: $_"
    exit 1
}

Write-Host "Keystore fix complete!"