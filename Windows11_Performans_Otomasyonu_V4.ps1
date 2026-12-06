# ============================================================
# WINDOWS 11 TEMIZLIK VE PERFORMANS V4 FINAL
# PowerShell 5.1 - YONETICI
# V3 + V3.1 + SON DUZELTMELER
# ============================================================
& {
    $ErrorActionPreference = 'Continue'
    $ProgressPreference = 'SilentlyContinue'
    $Admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $Admin) {
        Write-Host 'YONETICI OLARAK CALISTIRIN!' -ForegroundColor Red
        return
    }
    $Root = 'C:\WindowsPerformans'
    New-Item $Root -ItemType Directory -Force | Out-Null
    Start-Transcript "$Root\V4-Rapor.txt" -Append
    $Removed = 0
    $Provisioned = 0
    $StartupRemoved = 0
    $Freed = 0

    function Baslik($Text) {
        Write-Host "`n===== $Text =====" -ForegroundColor Cyan
    }
    function Ayar($Key, $Name, $Value, $Type = 'REG_DWORD') {
        reg.exe add $Key /v $Name /t $Type /d $Value /f | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "BASARILI: $Name" -ForegroundColor Green
        } else {
            Write-Warning "UYGULANAMADI: $Name"
        }
    }

    try {
        # 01 - SISTEM BILGILERI
        Baslik 'SISTEM BILGILERI'
        Get-CimInstance Win32_OperatingSystem |
            Select-Object Caption, Version, BuildNumber, OSArchitecture | Format-List

        # 02 - GERI YUKLEME NOKTASI
        Baslik 'GERI YUKLEME NOKTASI'
        try {
            Checkpoint-Computer -Description 'Performans V4 Oncesi' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
            Write-Host 'Geri yukleme noktasi olusturuldu.' -ForegroundColor Green
        } catch {
            Write-Warning 'Geri yukleme noktasi olusturulamadi.'
        }

        # 03 - GEREKSIZ UYGULAMALAR
        Baslik 'GEREKSIZ UYGULAMALAR KALDIRILIYOR'
        $Targets = @(
            'Clipchamp.Clipchamp',
            'Microsoft.BingNews',
            'Microsoft.BingWeather',
            'Microsoft.GamingApp',
            'Microsoft.GamingServices',
            'Microsoft.GetHelp',
            'Microsoft.Getstarted',
            'Microsoft.MicrosoftOfficeHub',
            'Microsoft.MicrosoftSolitaireCollection',
            'Microsoft.OutlookForWindows',
            'Microsoft.PowerAutomateDesktop',
            'Microsoft.Todos',
            'Microsoft.Windows.DevHome',
            'Microsoft.DevHome',
            'Microsoft.WindowsFeedbackHub',
            'Microsoft.Xbox.TCUI',
            'Microsoft.XboxApp',
            'Microsoft.XboxGameOverlay',
            'Microsoft.XboxGamingOverlay',
            'Microsoft.XboxIdentityProvider',
            'Microsoft.XboxSpeechToTextOverlay',
            'Microsoft.YourPhone',
            'Microsoft.ZuneMusic',
            'Microsoft.ZuneVideo',
            'MicrosoftWindows.CrossDevice',
            'Microsoft.WindowsMaps',
            'Microsoft.People',
            'Microsoft.SkypeApp',
            'MicrosoftCorporationII.MicrosoftFamily',
            'MicrosoftTeams',
            'MSTeams',
            'Microsoft.MixedReality.Portal',
            'Microsoft.Microsoft3DViewer',
            'Microsoft.Print3D',
            '*WhatsApp*',
            '*LinkedIn*',
            '*Adobe*Express*',
            '*Spotify*',
            '*CandyCrush*'
        )
        function IsTarget($Name) {
            foreach ($Target in $Targets) {
                if ($Name -like $Target) { return $true }
            }
            return $false
        }
        $Packages = @(
            Get-AppxPackage -AllUsers -PackageTypeFilter Main,Bundle |
                Where-Object { (IsTarget $_.Name) -and -not $_.NonRemovable -and -not $_.IsFramework } |
                Sort-Object PackageFullName -Unique
        )
        foreach ($Pkg in $Packages) {
            try {
                Remove-AppxPackage -AllUsers -Package $Pkg.PackageFullName -ErrorAction Stop
                $Removed++
                Write-Host "KALDIRILDI: $($Pkg.Name)" -ForegroundColor Green
            } catch {
                Write-Warning "KALDIRILAMADI: $($Pkg.Name)"
            }
        }

        # 04 - YENI KULLANICI PAKETLERI
        Baslik 'YENI KULLANICI PAKETLERI'
        Get-AppxProvisionedPackage -Online |
            Where-Object { IsTarget $_.DisplayName } |
            ForEach-Object {
                try {
                    Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction Stop | Out-Null
                    $Provisioned++
                    Write-Host "YENI PROFILDEN SILINDI: $($_.DisplayName)" -ForegroundColor Green
                } catch {
                    Write-Warning "KALDIRILAMADI: $($_.DisplayName)"
                }
            }

        # 05 - GEREKSIZ BASLANGIC PROGRAMLARI
        Baslik 'OTOMATIK BASLANGIC TEMIZLIGI'
        $RunKeys = @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
            'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run',
            'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'
        )
        $Pattern = '^(OneDriveSetup|OneDrive|GoogleChromeAutoLaunch.*|Adobe Acrobat Synchronizer)$'
        $Backup = @()
        foreach ($Key in $RunKeys) {
            if (Test-Path $Key) {
                $Item = Get-Item $Key
                foreach ($Name in $Item.GetValueNames()) {
                    if ($Name -match $Pattern) {
                        $Backup += [PSCustomObject]@{
                            Path = $Key
                            Name = $Name
                            Value = $Item.GetValue($Name)
                            Type = $Item.GetValueKind($Name).ToString()
                        }
                    }
                }
            }
        }
        if ($Backup.Count -gt 0) {
            $BackupPath = Join-Path $Root ('BaslangicYedek-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
            $Backup | ConvertTo-Json -Depth 5 | Set-Content $BackupPath -Encoding UTF8 -ErrorAction Stop
            foreach ($Entry in $Backup) {
                try {
                    Remove-ItemProperty -Path $Entry.Path -Name $Entry.Name -ErrorAction Stop
                    $StartupRemoved++
                    Write-Host "BASLANGICTAN KALDIRILDI: $($Entry.Name)" -ForegroundColor Green
                } catch {
                    Write-Warning "KALDIRILAMADI: $($Entry.Name)"
                }
            }
        }

        # 06 - CHROME VE EDGE ARKA PLAN
        Baslik 'TARAYICI ARKA PLAN AYARLARI'
        Ayar 'HKLM\SOFTWARE\Policies\Google\Chrome' 'BackgroundModeEnabled' 0
        Ayar 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'BackgroundModeEnabled' 0
        Ayar 'HKLM\SOFTWARE\Policies\Microsoft\Edge' 'StartupBoostEnabled' 0

        # 07 - WINDOWS VE STORE GUNCELLEMELERI
        Baslik 'OTOMATIK GUNCELLEMELER'
        Ayar 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'NoAutoUpdate' 1
        Ayar 'HKLM\SOFTWARE\Policies\Microsoft\WindowsStore' 'AutoDownload' 2
        # Windows Update servisleri korunur. Store indirme ozelligi korunur.
        # Guvenlik yamalari kontrollu olarak manuel uygulanmalidir.

        # 08 - REKLAM VE ONERILERI KAPAT
        Baslik 'WINDOWS REKLAMLARI VE ONERILERI'
        $Content = 'HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
        $ContentValues = @(
            'ContentDeliveryAllowed', 'OemPreInstalledAppsEnabled', 'PreInstalledAppsEnabled',
            'PreInstalledAppsEverEnabled', 'SilentInstalledAppsEnabled', 'SystemPaneSuggestionsEnabled',
            'SoftLandingEnabled', 'SubscribedContent-338387Enabled', 'SubscribedContent-338388Enabled',
            'SubscribedContent-338389Enabled', 'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled'
        )
        foreach ($Value in $ContentValues) { Ayar $Content $Value 0 }
        Ayar 'HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 1
        Ayar 'HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableCloudOptimizedContent' 1

        # 09 - BASLAT VE GOREV CUBUGU
        Baslik 'BASLAT VE GOREV CUBUGU'
        $Explorer = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        Ayar $Explorer 'Start_IrisRecommendations' 0
        Ayar $Explorer 'Start_AccountNotifications' 0
        Ayar $Explorer 'ShowTaskViewButton' 0
        # TaskbarDa yetki hatasi nedeniyle kullanilmiyor.
        Ayar 'HKLM\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0

        # 10 - GEREKSIZ BASLAT KISAYOLLARI
        Baslik 'GEREKSIZ BASLAT KISAYOLLARI'
        $ShortcutPattern = '^(Xbox|Solitaire|Clipchamp|Spotify|WhatsApp|LinkedIn|Candy Crush|Skype|Adobe Express|Dev Home|Microsoft To Do|Feedback Hub|Get Help|Get Started|Phone Link|Microsoft News|Microsoft Weather)(\s|$)'
        $StartFolders = @(
            "$env:ProgramData\Microsoft\Windows\Start Menu\Programs",
            "$env:APPDATA\Microsoft\Windows\Start Menu\Programs"
        )
        Get-CimInstance Win32_UserProfile |
            Where-Object { -not $_.Special -and $_.LocalPath } |
            ForEach-Object {
                $StartFolders += Join-Path $_.LocalPath 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs'
            }
        foreach ($Folder in ($StartFolders | Sort-Object -Unique)) {
            if (Test-Path $Folder) {
                Get-ChildItem -LiteralPath $Folder -File -Recurse -ErrorAction SilentlyContinue |
                    Where-Object { $_.Extension -in '.lnk', '.url' -and $_.BaseName -match $ShortcutPattern } |
                    ForEach-Object {
                        try {
                            $BackupDir = Join-Path "$Root\KisayolYedek" ([guid]::NewGuid().ToString())
                            New-Item $BackupDir -ItemType Directory -Force | Out-Null
                            Copy-Item -LiteralPath $_.FullName -Destination $BackupDir -ErrorAction Stop
                            Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop
                            Write-Host "KISAYOL SILINDI: $($_.Name)" -ForegroundColor Green
                        } catch {
                            Write-Warning 'Kisayol temizlenemedi.'
                        }
                    }
            }
        }

        # 11 - BASLAT MENUSU SABITLEMELERI
        Baslik 'BASLAT MENUSU SADELESTIRILIYOR'
        $Pins = @(
            @{ desktopAppId = 'Microsoft.Windows.Explorer' },
            @{ packagedAppId = 'Microsoft.WindowsStore_8wekyb3d8bbwe!App' },
            @{ packagedAppId = 'windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel' },
            @{ packagedAppId = 'Microsoft.WindowsCalculator_8wekyb3d8bbwe!App' },
            @{ packagedAppId = 'Microsoft.Windows.Photos_8wekyb3d8bbwe!App' },
            @{ packagedAppId = 'Microsoft.Paint_8wekyb3d8bbwe!App' }
        )
        $Chrome = @(
            "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
            "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe"
        ) | Where-Object { Test-Path $_ } | Select-Object -First 1
        if ($Chrome) {
            $LinkPath = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Google Chrome.lnk"
            if (-not (Test-Path $LinkPath)) {
                try {
                    $Shell = New-Object -ComObject WScript.Shell
                    $Link = $Shell.CreateShortcut($LinkPath)
                    $Link.TargetPath = $Chrome
                    $Link.Save()
                } catch {
                    Write-Warning 'Chrome kisayolu olusturulamadi.'
                }
            }
            if (Test-Path $LinkPath) {
                $Pins += @{ desktopAppLink = '%ALLUSERSPROFILE%\Microsoft\Windows\Start Menu\Programs\Google Chrome.lnk' }
            }
        }
        $Layout = @{ applyOnce = $true; pinnedList = $Pins } | ConvertTo-Json -Depth 8 -Compress
        $LayoutFile = "$Root\LayoutModification.json"
        [IO.File]::WriteAllText($LayoutFile, $Layout, (New-Object Text.UTF8Encoding($false)))
        $DefaultProfile = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList').Default
        if ($DefaultProfile) {
            $DefaultProfile = [Environment]::ExpandEnvironmentVariables($DefaultProfile)
        } else {
            $DefaultProfile = "$env:SystemDrive\Users\Default"
        }
        $DefaultShell = Join-Path $DefaultProfile 'AppData\Local\Microsoft\Windows\Shell'
        New-Item $DefaultShell -ItemType Directory -Force | Out-Null
        Copy-Item -LiteralPath $LayoutFile -Destination "$DefaultShell\LayoutModification.json" -Force
        $AdmxFile = "$env:windir\PolicyDefinitions\StartMenu.admx"
        if (Test-Path $AdmxFile) {
            try {
                [xml]$Admx = Get-Content $AdmxFile -Raw
                $Policies = @($Admx.policyDefinitions.policies.policy | Where-Object { $_.name -match 'ConfigureStartPins' })
                $Applied = $false
                foreach ($Policy in $Policies) {
                    $PolicyKey = [string]$Policy.key
                    if (-not $PolicyKey) { continue }
                    $Path = "HKLM:\$PolicyKey"
                    if ($Policy.class -eq 'User') { $Path = "HKCU:\$PolicyKey" }
                    foreach ($Element in $Policy.elements.ChildNodes) {
                        if ($Element.LocalName -eq 'text' -and $Element.valueName) {
                            New-Item $Path -Force | Out-Null
                            New-ItemProperty -Path $Path -Name ([string]$Element.valueName) -Value $LayoutFile -PropertyType String -Force -ErrorAction Stop | Out-Null
                            if ($Policy.valueName -and $Policy.enabledValue.decimal.value) {
                                New-ItemProperty -Path $Path -Name ([string]$Policy.valueName) -Value ([int]$Policy.enabledValue.decimal.value) -PropertyType DWord -Force -ErrorAction Stop | Out-Null
                            }
                            $Applied = $true
                        }
                    }
                }
                if ($Applied) {
                    Write-Host 'Baslat ilkesi yazildi.' -ForegroundColor Green
                } else {
                    Write-Warning 'Baslat ilkesi desteklenmiyor. Yeni profil duzeni hazirlandi.'
                }
            } catch {
                Write-Warning "Baslat ilkesi uygulanamadi: $_"
            }
        } else {
            Write-Warning 'StartMenu ADMX bulunamadi.'
        }

        # 12 - GORSEL PERFORMANS AYARLARI
        Baslik 'GORSEL PERFORMANS AYARLARI'
        Ayar $Explorer 'TaskbarAnimations' 0
        Ayar $Explorer 'ListviewShadow' 0
        Ayar $Explorer 'ListviewAlphaSelect' 0
        Ayar $Explorer 'IconsOnly' 0
        Ayar $Explorer 'DisablePreviewDesktop' 1
        Ayar 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting' 3
        Ayar 'HKCU\Software\Microsoft\Windows\DWM' 'EnableAeroPeek' 0
        Ayar 'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 0
        $Desktop = 'HKCU\Control Panel\Desktop'
        Ayar $Desktop 'MenuShowDelay' '100' 'REG_SZ'
        Ayar $Desktop 'DragFullWindows' '0' 'REG_SZ'
        Ayar $Desktop 'FontSmoothing' '2' 'REG_SZ'
        Ayar "$Desktop\WindowMetrics" 'MinAnimate' '0' 'REG_SZ'

        # 13 - XBOX VE GAME DVR
        Baslik 'XBOX VE GAME DVR'
        Ayar 'HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR' 'AllowGameDVR' 0
        Ayar 'HKCU\System\GameConfigStore' 'GameDVR_Enabled' 0
        Ayar 'HKCU\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0

        # 14 - YUKSEK PERFORMANS GUC PLANI
        Baslik 'YUKSEK PERFORMANS GUC PLANI'
        powercfg.exe /setactive SCHEME_MIN
        if ($LASTEXITCODE -eq 0) {
            Write-Host 'Yuksek performans aktif.' -ForegroundColor Green
        } else {
            Write-Warning 'Yuksek performans plani desteklenmiyor.'
        }

        # 15 - GECICI DOSYALARI TEMIZLE
        Baslik 'GECICI DOSYALAR TEMIZLENIYOR'
        $TempFolders = @($env:TEMP, "$env:windir\Temp") | Sort-Object -Unique
        foreach ($Folder in $TempFolders) {
            if ($Folder -and (Test-Path $Folder)) {
                Get-ChildItem -LiteralPath $Folder -Recurse -File -Force -ErrorAction SilentlyContinue |
                    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-7) -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
                    ForEach-Object {
                        try {
                            $Size = $_.Length
                            Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop
                            $Freed += $Size
                        } catch {}
                    }
            }
        }
        Write-Host "Temizlenen alan: $([math]::Round($Freed / 1MB, 2)) MB"

        # 16 - GUNCELLEME VE WIDGETS KONTROLU
        Baslik 'WINDOWS UPDATE KONTROL'
        reg.exe query 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' /v NoAutoUpdate
        Baslik 'MICROSOFT STORE KONTROL'
        reg.exe query 'HKLM\SOFTWARE\Policies\Microsoft\WindowsStore' /v AutoDownload
        Baslik 'WIDGETS KONTROL'
        reg.exe query 'HKLM\SOFTWARE\Policies\Microsoft\Dsh' /v AllowNewsAndInterests

        # 17 - KALAN UYGULAMALARI KONTROL ET
        Baslik 'KALAN GEREKSIZ UYGULAMALAR'
        $Remaining = @(Get-AppxPackage -AllUsers | Where-Object { IsTarget $_.Name } | Select-Object -ExpandProperty Name -Unique)
        if ($Remaining.Count -gt 0) {
            Write-Warning 'KALAN HEDEF UYGULAMALAR:'
            $Remaining
        } else {
            Write-Host 'Hedef uygulamalar temizlendi.' -ForegroundColor Green
        }
        $RemainingProv = @(Get-AppxProvisionedPackage -Online | Where-Object { IsTarget $_.DisplayName } | Select-Object -ExpandProperty DisplayName -Unique)
        if ($RemainingProv.Count -gt 0) {
            Write-Warning 'KALAN HAZIR PAKETLER:'
            $RemainingProv
        } else {
            Write-Host 'Hedef hazir paket kalmadi.' -ForegroundColor Green
        }

        # 18 - BASLANGIC SON KONTROL
        Baslik 'BASLANGIC PROGRAMLARI SON DURUM'
        $Startup = Get-CimInstance Win32_StartupCommand | Select-Object Name, Command, Location, User
        $Startup | Format-Table -AutoSize
        $Startup | Export-Csv "$Root\Baslangic-Son-Durum.csv" -NoTypeInformation -Encoding UTF8

        # 19 - MICROSOFT STORE KONTROLU
        Baslik 'MICROSOFT STORE DURUMU'
        $Store = Get-AppxPackage -AllUsers -Name Microsoft.WindowsStore
        if ($Store) {
            Write-Host 'Microsoft Store paketi mevcut.' -ForegroundColor Green
        } else {
            Write-Warning 'Microsoft Store paketi bulunamadi.'
        }

        # 20 - FINAL RAPOR
        Baslik 'V4 FINAL RAPOR'
        Write-Host "Kaldirilan uygulama paketi : $Removed"
        Write-Host "Kaldirilan hazir paket    : $Provisioned"
        Write-Host "Kapatilan baslangic       : $StartupRemoved"
        Write-Host "Temizlenen alan          : $([math]::Round($Freed / 1MB, 2)) MB"
        Write-Host ''
        Write-Host 'Office korunuyor.'
        Write-Host 'Chrome ve Edge korunuyor.'
        Write-Host 'Adobe Acrobat korunuyor.'
        Write-Host 'WinRAR korunuyor.'
        Write-Host 'OneDrive kaldirilmiyor.'
        Write-Host 'Antivirus ayarlari korunuyor.'
        Write-Host 'Suruculer korunuyor.'
        Write-Host 'Kullanici dosyalari korunuyor.'
        Write-Host 'Ag ayarlarina dokunulmadi.'
        Write-Host ''
        Write-Host 'Rapor: C:\WindowsPerformans\V4-Rapor.txt'
        Write-Host "`nV4 FINAL TAMAMLANDI." -ForegroundColor Green
        Write-Host 'BILGISAYARI YENIDEN BASLATIN.' -ForegroundColor Yellow
    } catch {
        Write-Warning "ISLEM HATASI: $_"
    } finally {
        Stop-Transcript
    }
}
