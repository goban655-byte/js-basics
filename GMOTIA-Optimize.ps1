#Requires -Version 5.1
<#
.SYNOPSIS
    GMOTIA Optimize — Windows Optimizer for CS2
.DESCRIPTION
    PowerShell-скрипт для оптимизации Windows под Counter-Strike 2.
    Вдохновлён настройками CyberX (ios1ph).
    Интерактивный режим — каждый шаг спрашивает подтверждение [Y/N].
.NOTES
    Запускать от имени Администратора!
#>

# ═══════════════════════════════════════════════════════════════
#  BLOCK 0: INITIALIZATION
# ═══════════════════════════════════════════════════════════════

# --- Force UTF-8 output ---
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

# --- Admin check & auto-elevate ---
$currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "`n[!] Скрипт требует права Администратора. Перезапуск..." -ForegroundColor Yellow
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

# --- Tracking results ---
$script:Results = @()

# --- Helper Functions ---

function Write-Logo {
    $logo = @"

    ╔══════════════════════════════════════════════════════╗
    ║                                                      ║
    ║      ██████╗ ███╗   ███╗ ██████╗ ████████╗           ║
    ║     ██╔════╝ ████╗ ████║██╔═══██╗╚══██╔══╝           ║
    ║     ██║  ███╗██╔████╔██║██║   ██║   ██║              ║
    ║     ██║   ██║██║╚██╔╝██║██║   ██║   ██║              ║
    ║     ╚██████╔╝██║ ╚═╝ ██║╚██████╔╝   ██║              ║
    ║      ╚═════╝ ╚═╝     ╚═╝ ╚═════╝    ╚═╝              ║
    ║                                                      ║
    ║           O P T I M I Z E   v1.0                     ║
    ║        Windows Optimizer for CS2                     ║
    ║                                                      ║
    ╚══════════════════════════════════════════════════════╝
"@
    Write-Host $logo -ForegroundColor Cyan
    Write-Host "    Основано на настройках CyberX (ios1ph)" -ForegroundColor DarkGray
    Write-Host "    $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor DarkGray
    Write-Host ""
}

function Write-Status {
    param(
        [string]$Message,
        [ValidateSet("Success","Error","Skip","Info")]
        [string]$Type = "Info"
    )
    switch ($Type) {
        "Success" { Write-Host "  [+] $Message" -ForegroundColor Green }
        "Error"   { Write-Host "  [X] $Message" -ForegroundColor Red }
        "Skip"    { Write-Host "  [~] $Message" -ForegroundColor Yellow }
        "Info"    { Write-Host "  [i] $Message" -ForegroundColor Cyan }
    }
}

function Write-Header {
    param(
        [string]$Title,
        [string]$Description,
        [int]$Number
    )
    Write-Host ""
    Write-Host "  ═══════════════════════════════════════════════════" -ForegroundColor DarkCyan
    Write-Host "    MODULE $Number`: $Title" -ForegroundColor White
    Write-Host "  ═══════════════════════════════════════════════════" -ForegroundColor DarkCyan
    if ($Description) {
        Write-Host "    $Description" -ForegroundColor Gray
    }
    Write-Host ""
}

function Confirm-Step {
    param([string]$Prompt = "Применить?")

    $selected = 0  # 0 = Да, 1 = Нет
    [Console]::CursorVisible = $false

    try {
        while ($true) {
            $cursorY = [Console]::CursorTop
            [Console]::SetCursorPosition(0, $cursorY)

            Write-Host "  $Prompt  " -NoNewline -ForegroundColor White

            if ($selected -eq 0) {
                Write-Host " > " -NoNewline -ForegroundColor Cyan
                Write-Host " ДА " -NoNewline -ForegroundColor Black -BackgroundColor Cyan
                Write-Host "   " -NoNewline
                Write-Host "   НЕТ  " -NoNewline -ForegroundColor DarkGray
            } else {
                Write-Host "   ДА  " -NoNewline -ForegroundColor DarkGray
                Write-Host "  " -NoNewline
                Write-Host " > " -NoNewline -ForegroundColor Red
                Write-Host " НЕТ " -NoNewline -ForegroundColor Black -BackgroundColor Red
            }
            Write-Host "          " -NoNewline  # clear trailing chars

            $key = [Console]::ReadKey($true)

            switch ($key.Key) {
                "LeftArrow"  { $selected = 0 }
                "RightArrow" { $selected = 1 }
                "UpArrow"    { $selected = 0 }
                "DownArrow"  { $selected = 1 }
                "Tab"        { $selected = if ($selected -eq 0) { 1 } else { 0 } }
                "Enter" {
                    [Console]::CursorVisible = $true
                    if ($selected -eq 0) {
                        Write-Host "`r  $Prompt   [+] ДА                          " -ForegroundColor Green
                    } else {
                        Write-Host "`r  $Prompt   [~] НЕТ                         " -ForegroundColor Yellow
                    }
                    return ($selected -eq 0)
                }
                default {
                    # Y/Д = Да, N/Н = Нет
                    $c = $key.KeyChar
                    if ($c -eq 'y' -or $c -eq 'Y' -or $c -eq 'д' -or $c -eq 'Д') { $selected = 0 }
                    if ($c -eq 'n' -or $c -eq 'N' -or $c -eq 'н' -or $c -eq 'Н') { $selected = 1 }
                }
            }
        }
    } finally {
        [Console]::CursorVisible = $true
    }
}

function Set-RegistryValue {
    param(
        [string]$Path,
        [string]$Name,
        $Value,
        [string]$Type = "DWord"
    )
    try {
        if (-not (Test-Path $Path)) {
            New-Item -Path $Path -Force | Out-Null
        }
        Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type $Type -Force -ErrorAction Stop
        return $true
    } catch {
        Write-Status "Ошибка: $($_.Exception.Message)" -Type Error
        return $false
    }
}

function Stop-And-Disable-Service {
    param([string]$ServiceName)
    try {
        $svc = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
        if ($svc) {
            if ($svc.Status -eq 'Running') {
                Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue
            }
            Set-Service -Name $ServiceName -StartupType Disabled -ErrorAction SilentlyContinue
            # Also set via registry for stubborn services
            $regPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$ServiceName"
            if (Test-Path $regPath) {
                Set-ItemProperty -Path $regPath -Name "Start" -Value 4 -Type DWord -Force -ErrorAction SilentlyContinue
            }
            return $true
        } else {
            Write-Status "Служба $ServiceName не найдена — пропуск" -Type Skip
            return $true
        }
    } catch {
        return $false
    }
}

function Disable-ScheduledTaskSafe {
    param([string]$TaskPath, [string]$TaskName = "*")
    try {
        $tasks = Get-ScheduledTask -TaskPath $TaskPath -ErrorAction SilentlyContinue
        if ($TaskName -ne "*") {
            $tasks = $tasks | Where-Object { $_.TaskName -like $TaskName }
        }
        foreach ($task in $tasks) {
            Disable-ScheduledTask -TaskPath $task.TaskPath -TaskName $task.TaskName -ErrorAction SilentlyContinue | Out-Null
        }
        return $true
    } catch {
        return $false
    }
}

# ═══════════════════════════════════════════════════════════════
#  SHOW LOGO
# ═══════════════════════════════════════════════════════════════
Clear-Host
Write-Logo
Write-Host "  [!] Скрипт запущен от имени Администратора" -ForegroundColor Green
Write-Host ""

# ═══════════════════════════════════════════════════════════════
#  BLOCK 1: RESTORE POINT & BACKUP
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Бэкап и точка восстановления" -Description "Создаёт точку восстановления и экспортирует ключи реестра." -Number 0

if (Confirm-Step -Prompt "Создать точку восстановления и бэкап реестра?") {
    Write-Status "Создание точки восстановления..." -Type Info

    try {
        # Enable System Restore if disabled
        Enable-ComputerRestore -Drive "C:\" -ErrorAction SilentlyContinue
        Checkpoint-Computer -Description "GMOTIA Optimize Backup" -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
        Write-Status "Точка восстановления создана" -Type Success
    } catch {
        Write-Status "Не удалось создать точку восстановления: $($_.Exception.Message)" -Type Error
    }

    # Registry backup
    $backupDir = Join-Path $PSScriptRoot "GMOTIA-Backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

    $regKeys = @(
        "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR",
        "HKCU\System\GameConfigStore",
        "HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection",
        "HKCU\Control Panel\Mouse",
        "HKCU\Control Panel\Desktop",
        "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects",
        "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize",
        "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications",
        "HKLM\SYSTEM\CurrentControlSet\Services\mouclass\Parameters",
        "HKLM\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters"
    )

    Write-Status "Экспорт ключей реестра в $backupDir ..." -Type Info
    $i = 0
    foreach ($key in $regKeys) {
        $i++
        $fileName = "backup_$i.reg"
        $filePath = Join-Path $backupDir $fileName
        $result = Start-Process -FilePath "reg.exe" -ArgumentList "export `"$key`" `"$filePath`" /y" -Wait -NoNewWindow -PassThru -ErrorAction SilentlyContinue
    }
    Write-Status "Бэкап реестра сохранён: $backupDir" -Type Success
    $script:Results += [PSCustomObject]@{Module="Бэкап"; Status="+"}
} else {
    Write-Status "Бэкап пропущен" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Бэкап"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 2: DISABLE WINDOWS UPDATE
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Windows Update" -Description "Отключает службы обновлений Windows и очищает SoftwareDistribution." -Number 1

if (Confirm-Step) {
    $ok = $true
    # Kill SystemSettings if running
    Stop-Process -Name "SystemSettings" -Force -ErrorAction SilentlyContinue

    # Stop and disable services
    $updateServices = @("wuauserv", "UsoSvc", "WaaSMedicSvc", "BITS", "DoSvc")
    foreach ($svc in $updateServices) {
        $r = Stop-And-Disable-Service -ServiceName $svc
        if ($r) { Write-Status "Служба $svc отключена" -Type Success }
        else    { Write-Status "Не удалось отключить $svc" -Type Error; $ok = $false }
    }

    # Disable scheduled tasks
    $updateTasks = @(
        "\Microsoft\Windows\WindowsUpdate\",
        "\Microsoft\Windows\UpdateOrchestrator\",
        "\Microsoft\Windows\WaaSMedic\"
    )
    foreach ($tp in $updateTasks) {
        Disable-ScheduledTaskSafe -TaskPath $tp
    }
    Write-Status "Запланированные задачи обновлений отключены" -Type Success

    # Remove SoftwareDistribution
    $sdPath = "C:\Windows\SoftwareDistribution"
    if (Test-Path $sdPath) {
        Remove-Item -Path $sdPath -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -Path $sdPath -ItemType Directory -Force | Out-Null
        Write-Status "SoftwareDistribution очищена" -Type Success
    }

    $script:Results += [PSCustomObject]@{Module="Windows Update"; Status=if($ok){"+"}else{"X"}}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Windows Update"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 3: DISABLE XBOX GAME BAR / GAME DVR
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Xbox Game Bar / Game DVR" -Description "Отключает Xbox Game Bar, Game DVR и связанные службы." -Number 2

if (Confirm-Step) {
    $ok = $true

    # Registry settings
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR" -Name "AppCaptureEnabled" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" -Name "AllowGameDVR" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\GameBar" -Name "UseNexusForGameBarEnabled" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\GameBar" -Name "AutoGameModeEnabled" -Value 0)

    if ($ok) { Write-Status "Реестр Game DVR обновлён" -Type Success }

    # Disable Xbox services
    $xboxServices = @("XblAuthManager", "XblGameSave", "XboxGipSvc", "XboxNetApiSvc")
    foreach ($svc in $xboxServices) {
        Stop-And-Disable-Service -ServiceName $svc | Out-Null
    }
    Write-Status "Xbox-службы отключены" -Type Success

    $script:Results += [PSCustomObject]@{Module="Xbox Game Bar"; Status=if($ok){"+"}else{"X"}}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Xbox Game Bar"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 4: DISABLE TELEMETRY & DIAGNOSTICS
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Телеметрия и диагностика" -Description "Отключает сбор данных, телеметрию и диагностические службы." -Number 3

if (Confirm-Step) {
    $ok = $true

    # Disable services
    $telemetryServices = @("DiagTrack", "dmwappushservice", "diagnosticshub.standardcollector.service")
    foreach ($svc in $telemetryServices) {
        $r = Stop-And-Disable-Service -ServiceName $svc
        if ($r) { Write-Status "Служба $svc отключена" -Type Success }
    }

    # Registry
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" -Name "AllowTelemetry" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection" -Name "AllowTelemetry" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" -Name "DoNotShowFeedbackNotifications" -Value 1)

    if ($ok) { Write-Status "Телеметрия отключена в реестре" -Type Success }

    # Disable scheduled tasks
    $telemetryTasks = @(
        "\Microsoft\Windows\Application Experience\",
        "\Microsoft\Windows\Customer Experience Improvement Program\",
        "\Microsoft\Windows\Autochk\"
    )
    foreach ($tp in $telemetryTasks) {
        Disable-ScheduledTaskSafe -TaskPath $tp
    }
    Write-Status "Задачи телеметрии отключены" -Type Success

    $script:Results += [PSCustomObject]@{Module="Телеметрия"; Status=if($ok){"+"}else{"X"}}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Телеметрия"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 5: DISABLE CORTANA
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Cortana" -Description "Отключает Cortana и удаляет UWP-пакет." -Number 4

if (Confirm-Step) {
    $ok = $true

    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" -Name "AllowCortana" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" -Name "AllowCortanaAboveLock" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" -Name "AllowSearchToUseLocation" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" -Name "ConnectedSearchUseWeb" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" -Name "DisableWebSearch" -Value 1)

    if ($ok) { Write-Status "Cortana отключена в реестре" -Type Success }

    # Remove Cortana UWP package
    try {
        Get-AppxPackage -Name "Microsoft.549981C3F5F10" -ErrorAction SilentlyContinue | Remove-AppxPackage -ErrorAction SilentlyContinue
        Write-Status "UWP-пакет Cortana удалён" -Type Success
    } catch {
        Write-Status "UWP-пакет Cortana не найден (возможно уже удалён)" -Type Skip
    }

    $script:Results += [PSCustomObject]@{Module="Cortana"; Status=if($ok){"+"}else{"X"}}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Cortana"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 6: DISABLE WINDOWS SEARCH INDEXER
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Windows Search Indexer" -Description "Отключает службу индексирования. Поиск станет медленнее, но система быстрее." -Number 5

if (Confirm-Step) {
    $r = Stop-And-Disable-Service -ServiceName "WSearch"
    if ($r) {
        Write-Status "Windows Search Indexer отключён" -Type Success
        $script:Results += [PSCustomObject]@{Module="Search Indexer"; Status="+"}
    } else {
        Write-Status "Не удалось отключить WSearch" -Type Error
        $script:Results += [PSCustomObject]@{Module="Search Indexer"; Status="X"}
    }
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Search Indexer"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 7: DISABLE SYSMAIN (SUPERFETCH)
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "SysMain (Superfetch)" -Description "Отключает предварительную загрузку приложений в память." -Number 6

if (Confirm-Step) {
    $r = Stop-And-Disable-Service -ServiceName "SysMain"
    if ($r) {
        Write-Status "SysMain (Superfetch) отключён" -Type Success
        $script:Results += [PSCustomObject]@{Module="SysMain"; Status="+"}
    } else {
        Write-Status "Не удалось отключить SysMain" -Type Error
        $script:Results += [PSCustomObject]@{Module="SysMain"; Status="X"}
    }
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="SysMain"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 8: DISABLE WINDOWS DEFENDER / SMARTSCREEN
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Windows Defender / SmartScreen" -Description "Отключает антивирус и SmartScreen. ВНИМАНИЕ: снижает безопасность!" -Number 7

Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Red
Write-Host "  ║  ⚠  ВНИМАНИЕ: Отключение Defender снижает       ║" -ForegroundColor Red
Write-Host "  ║     безопасность системы! Используйте только    ║" -ForegroundColor Red
Write-Host "  ║     на игровых/тестовых машинах!                ║" -ForegroundColor Red
Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Red
Write-Host ""

if (Confirm-Step -Prompt "Отключить Windows Defender и SmartScreen? (ОПАСНО)") {
    $ok = $true

    # Disable real-time protection via registry/policy
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender" -Name "DisableAntiSpyware" -Value 1)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection" -Name "DisableRealtimeMonitoring" -Value 1)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection" -Name "DisableBehaviorMonitoring" -Value 1)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection" -Name "DisableOnAccessProtection" -Value 1)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection" -Name "DisableScanOnRealtimeEnable" -Value 1)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Spynet" -Name "SpynetReporting" -Value 0)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Spynet" -Name "SubmitSamplesConsent" -Value 2)

    if ($ok) { Write-Status "Windows Defender отключён через политики" -Type Success }

    # Disable SmartScreen
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer" -Name "SmartScreenEnabled" -Value "Off" -Type String | Out-Null
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppHost" -Name "EnableWebContentEvaluation" -Value 0 | Out-Null
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -Name "EnableSmartScreen" -Value 0 | Out-Null
    Write-Status "SmartScreen отключён" -Type Success

    # Disable Defender services
    Stop-And-Disable-Service -ServiceName "WdNisSvc" | Out-Null
    Stop-And-Disable-Service -ServiceName "SecurityHealthService" | Out-Null
    Write-Status "Службы Defender отключены" -Type Success

    # Note about Tamper Protection
    Write-Host ""
    Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Yellow
    Write-Host "  ║  Если Defender не отключился — выключите вручную ║" -ForegroundColor Yellow
    Write-Host "  ║  Tamper Protection в Параметры > Безопасность    ║" -ForegroundColor Yellow
    Write-Host "  ║  Windows > Защита от вирусов > Управление        ║" -ForegroundColor Yellow
    Write-Host "  ║  настройками > Защита от подделки = ВЫКЛ          ║" -ForegroundColor Yellow
    Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Yellow

    $script:Results += [PSCustomObject]@{Module="Defender/SmartScreen"; Status=if($ok){"+"}else{"X"}}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Defender/SmartScreen"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 9: DISABLE UNNECESSARY SCHEDULED TASKS
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Ненужные системные задачи" -Description "Отключает фоновые задачи диагностики, обслуживания и отчётов об ошибках." -Number 8

if (Confirm-Step) {
    $taskPaths = @(
        "\Microsoft\Windows\DiskDiagnostic\",
        "\Microsoft\Windows\Maintenance\",
        "\Microsoft\Windows\Power Efficiency Diagnostics\",
        "\Microsoft\Windows\Windows Error Reporting\",
        "\Microsoft\Windows\Feedback\Siuf\",
        "\Microsoft\Windows\Maps\",
        "\Microsoft\Windows\NlaSvc\",
        "\Microsoft\Windows\MemoryDiagnostic\",
        "\Microsoft\Windows\Defrag\",
        "\Microsoft\Windows\DiskCleanup\"
    )

    $disabled = 0
    foreach ($tp in $taskPaths) {
        $r = Disable-ScheduledTaskSafe -TaskPath $tp
        if ($r) { $disabled++ }
    }
    Write-Status "$disabled категорий задач отключено" -Type Success
    $script:Results += [PSCustomObject]@{Module="Scheduled Tasks"; Status="+"}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Scheduled Tasks"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 10: DISABLE VISUAL EFFECTS & ANIMATIONS
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Визуальные эффекты и анимации" -Description "Отключает прозрачность, анимации и эффекты для максимальной производительности." -Number 9

if (Confirm-Step) {
    $ok = $true

    # Set "Best Performance" visual effects
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects" -Name "VisualFXSetting" -Value 2)

    # Disable specific visual effects
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\Control Panel\Desktop" -Name "DragFullWindows" -Value "0" -Type String)
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\Control Panel\Desktop" -Name "MenuShowDelay" -Value "0" -Type String)
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\Control Panel\Desktop\WindowMetrics" -Name "MinAnimate" -Value "0" -Type String)

    # Disable transparency
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "EnableTransparency" -Value 0)

    # Disable animations
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\Control Panel\Desktop" -Name "UserPreferencesMask" -Value ([byte[]](0x90,0x12,0x03,0x80,0x10,0x00,0x00,0x00)) -Type Binary)

    # Disable window animations
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "TaskbarAnimations" -Value 0 | Out-Null
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\DWM" -Name "EnableAeroPeek" -Value 0 | Out-Null
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\DWM" -Name "AlwaysHibernateThumbnails" -Value 0 | Out-Null

    if ($ok) {
        Write-Status "Визуальные эффекты отключены (Best Performance)" -Type Success
        Write-Status "Прозрачность отключена" -Type Success
        Write-Status "Анимации отключены" -Type Success
    }

    $script:Results += [PSCustomObject]@{Module="Visual Effects"; Status=if($ok){"+"}else{"X"}}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Visual Effects"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 11: CLEAN TEMP FILES & CACHE
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Очистка временных файлов" -Description "Удаляет TEMP, кэш, Prefetch и очищает DNS." -Number 10

if (Confirm-Step) {
    $cleaned = 0

    # Clean temp directories
    $tempDirs = @(
        $env:TEMP,
        $env:TMP,
        "C:\Windows\Temp",
        "C:\Windows\Prefetch",
        "$env:LOCALAPPDATA\Temp"
    )

    foreach ($dir in $tempDirs) {
        if (Test-Path $dir) {
            $files = Get-ChildItem -Path $dir -Recurse -Force -ErrorAction SilentlyContinue
            $count = ($files | Measure-Object).Count
            Remove-Item -Path "$dir\*" -Recurse -Force -ErrorAction SilentlyContinue
            $cleaned += $count
            Write-Status "Очищено: $dir ($count объектов)" -Type Success
        }
    }

    # Clean thumbnail cache
    $thumbCache = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer\thumbcache_*.db"
    Remove-Item -Path $thumbCache -Force -ErrorAction SilentlyContinue
    Write-Status "Кэш миниатюр очищен" -Type Success

    # Flush DNS
    ipconfig /flushdns | Out-Null
    Write-Status "DNS кэш очищен" -Type Success

    # Clean font cache
    Stop-Service -Name "FontCache" -Force -ErrorAction SilentlyContinue
    Remove-Item -Path "C:\Windows\ServiceProfiles\LocalService\AppData\Local\FontCache\*" -Force -ErrorAction SilentlyContinue
    Start-Service -Name "FontCache" -ErrorAction SilentlyContinue

    Write-Status "Всего очищено ~$cleaned объектов" -Type Info
    $script:Results += [PSCustomObject]@{Module="Очистка TEMP"; Status="+"}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Очистка TEMP"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 12: DISABLE BACKGROUND UWP APPS
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Фоновые UWP-приложения" -Description "Отключает фоновую работу UWP-приложений и удаляет bloatware." -Number 11

if (Confirm-Step) {
    $ok = $true

    # Disable background access globally
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" -Name "GlobalUserDisabled" -Value 1)
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Search" -Name "BackgroundAppGlobalToggle" -Value 0)

    if ($ok) { Write-Status "Фоновые UWP-приложения отключены глобально" -Type Success }

    # Remove bloatware UWP packages
    $bloatware = @(
        "Microsoft.BingWeather",
        "Microsoft.GetHelp",
        "Microsoft.Getstarted",
        "Microsoft.MicrosoftOfficeHub",
        "Microsoft.MicrosoftSolitaireCollection",
        "Microsoft.People",
        "Microsoft.WindowsFeedbackHub",
        "Microsoft.WindowsMaps",
        "Microsoft.ZuneMusic",
        "Microsoft.ZuneVideo",
        "Microsoft.YourPhone",
        "Microsoft.MixedReality.Portal",
        "Microsoft.SkypeApp",
        "Microsoft.BingNews",
        "Microsoft.Todos",
        "Microsoft.WindowsAlarms",
        "Microsoft.WindowsSoundRecorder",
        "Microsoft.PowerAutomateDesktop",
        "MicrosoftTeams",
        "Clipchamp.Clipchamp"
    )

    $removed = 0
    foreach ($app in $bloatware) {
        $pkg = Get-AppxPackage -Name $app -ErrorAction SilentlyContinue
        if ($pkg) {
            try {
                $pkg | Remove-AppxPackage -ErrorAction SilentlyContinue
                $removed++
            } catch {}
        }
    }
    Write-Status "$removed UWP-пакетов удалено" -Type Success

    $script:Results += [PSCustomObject]@{Module="UWP Bloatware"; Status=if($ok){"+"}else{"X"}}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="UWP Bloatware"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 13: MOUSE & KEYBOARD OPTIMIZATION
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Мышь и клавиатура" -Description "MouseDataQueue=54, KeyboardDataQueue=50, отключение ускорения, MarkC fix." -Number 12

if (Confirm-Step) {
    $ok = $true

    # MouseDataQueueSize = 54 (0x36) — ios1ph recommendation
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Services\mouclass\Parameters" -Name "MouseDataQueueSize" -Value 0x36)
    Write-Status "MouseDataQueueSize = 54 (ios1ph)" -Type Success

    # KeyboardDataQueueSize = 50 (0x32)
    $ok = $ok -and (Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Services\kbdclass\Parameters" -Name "KeyboardDataQueueSize" -Value 0x32)
    Write-Status "KeyboardDataQueueSize = 50" -Type Success

    # Disable Enhance Pointer Precision (mouse acceleration)
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\Control Panel\Mouse" -Name "MouseSpeed" -Value "0" -Type String)
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold1" -Value "0" -Type String)
    $ok = $ok -and (Set-RegistryValue -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold2" -Value "0" -Type String)
    Write-Status "Ускорение мыши (Enhance Pointer Precision) отключено" -Type Success

    # MarkC mouse fix — linear SmoothMouse curves (1:1 raw input)
    $xCurve = [byte[]](0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
                        0xC0,0xCC,0x0C,0x00,0x00,0x00,0x00,0x00,
                        0x80,0x99,0x19,0x00,0x00,0x00,0x00,0x00,
                        0x40,0x66,0x26,0x00,0x00,0x00,0x00,0x00,
                        0x00,0x33,0x33,0x00,0x00,0x00,0x00,0x00)

    $yCurve = [byte[]](0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
                        0x00,0x00,0x38,0x00,0x00,0x00,0x00,0x00,
                        0x00,0x00,0x70,0x00,0x00,0x00,0x00,0x00,
                        0x00,0x00,0xA8,0x00,0x00,0x00,0x00,0x00,
                        0x00,0x00,0xE0,0x00,0x00,0x00,0x00,0x00)

    Set-RegistryValue -Path "HKCU:\Control Panel\Mouse" -Name "SmoothMouseXCurve" -Value $xCurve -Type Binary | Out-Null
    Set-RegistryValue -Path "HKCU:\Control Panel\Mouse" -Name "SmoothMouseYCurve" -Value $yCurve -Type Binary | Out-Null
    Write-Status "MarkC mouse fix применён (линейная кривая 1:1)" -Type Success

    $script:Results += [PSCustomObject]@{Module="Мышь/Клавиатура"; Status=if($ok){"+"}else{"X"}}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Мышь/Клавиатура"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 14: DISABLE NAGLE'S ALGORITHM (NETWORK OPTIMIZATION)
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "Nagle's Algorithm (сетевая оптимизация)" -Description "Отключает Nagle's Algorithm для минимальной задержки в онлайн-играх." -Number 13

if (Confirm-Step) {
    $ok = $true
    $basePath = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces"

    # Get all network interface GUIDs
    $interfaces = Get-ChildItem -Path $basePath -ErrorAction SilentlyContinue

    $count = 0
    foreach ($iface in $interfaces) {
        $ifacePath = $iface.PSPath
        Set-RegistryValue -Path $ifacePath -Name "TcpAckFrequency" -Value 1 | Out-Null
        Set-RegistryValue -Path $ifacePath -Name "TCPNoDelay" -Value 1 | Out-Null
        Set-RegistryValue -Path $ifacePath -Name "TcpDelAckTicks" -Value 0 | Out-Null
        $count++
    }
    Write-Status "Nagle's Algorithm отключён для $count интерфейсов" -Type Success

    # Global TCP optimization
    Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters" -Name "DefaultTTL" -Value 64 | Out-Null
    Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters" -Name "TcpMaxDataRetransmissions" -Value 5 | Out-Null

    # Disable network throttling
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" -Name "NetworkThrottlingIndex" -Value 0xFFFFFFFF | Out-Null
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" -Name "SystemResponsiveness" -Value 0 | Out-Null
    Write-Status "Сетевой тротлинг отключён" -Type Success

    $script:Results += [PSCustomObject]@{Module="Nagle's Algorithm"; Status="+"}
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Nagle's Algorithm"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 15: DISABLE HPET
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "HPET (High Precision Event Timer)" -Description "Отключает HPET для снижения латентности. Требует перезагрузку." -Number 14

if (Confirm-Step) {
    try {
        # Delete useplatformclock if set
        $r1 = Start-Process -FilePath "bcdedit.exe" -ArgumentList "/deletevalue useplatformclock" -Wait -NoNewWindow -PassThru -ErrorAction SilentlyContinue
        # Set useplatformtick
        $r2 = Start-Process -FilePath "bcdedit.exe" -ArgumentList "/set useplatformtick yes" -Wait -NoNewWindow -PassThru -ErrorAction SilentlyContinue
        # Disable dynamic tick
        $r3 = Start-Process -FilePath "bcdedit.exe" -ArgumentList "/set disabledynamictick yes" -Wait -NoNewWindow -PassThru -ErrorAction SilentlyContinue

        Write-Status "HPET отключён (bcdedit)" -Type Success
        Write-Status "Изменение вступит в силу после перезагрузки" -Type Info
        $script:Results += [PSCustomObject]@{Module="HPET"; Status="+"}
    } catch {
        Write-Status "Ошибка при отключении HPET: $($_.Exception.Message)" -Type Error
        $script:Results += [PSCustomObject]@{Module="HPET"; Status="X"}
    }
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="HPET"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 16: IMPORT BITSUM HIGHEST PERFORMANCE POWER PLAN
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "План электропитания Bitsum" -Description "Импортирует и активирует Bitsum Highest Performance план." -Number 15

if (Confirm-Step) {
    $powFile = Join-Path $PSScriptRoot "Bitsum Highest Performance (1).pow"

    if (Test-Path $powFile) {
        try {
            $output = powercfg /import "$powFile" 2>&1
            $guidMatch = [regex]::Match("$output", '([a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})')
            if ($guidMatch.Success) {
                $guid = $guidMatch.Groups[1].Value
                powercfg /setactive $guid
                Write-Status "План Bitsum импортирован и активирован (GUID: $guid)" -Type Success
                $script:Results += [PSCustomObject]@{Module="Power Plan"; Status="+"}
            } else {
                Write-Status "План импортирован, но GUID не найден. Активируйте вручную." -Type Error
                $script:Results += [PSCustomObject]@{Module="Power Plan"; Status="X"}
            }
        } catch {
            Write-Status "Ошибка импорта: $($_.Exception.Message)" -Type Error
            $script:Results += [PSCustomObject]@{Module="Power Plan"; Status="X"}
        }
    } else {
        Write-Status "Файл не найден: $powFile" -Type Error
        Write-Status "Положите 'Bitsum Highest Performance (1).pow' рядом со скриптом" -Type Info
        $script:Results += [PSCustomObject]@{Module="Power Plan"; Status="X"}
    }
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="Power Plan"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 17: NVIDIA PROFILE INSPECTOR SETTINGS
# ═══════════════════════════════════════════════════════════════
Write-Header -Title "NVIDIA настройки (Profile Inspector)" -Description "Скачивает NPI и применяет оптимальные настройки для CS2 (RTX 3070 CyberX)." -Number 16

if (Confirm-Step) {
    $npiDir = Join-Path $env:TEMP "GMOTIA_NPI"
    $npiZip = Join-Path $env:TEMP "GMOTIA_NPI.zip"
    $npiExe = Join-Path $npiDir "nvidiaProfileInspector.exe"

    # Create NPI profile XML
    $npiProfile = @'
<?xml version="1.0" encoding="utf-16"?>
<ArrayOfProfile>
  <Profile>
    <ProfileName>Base Profile</ProfileName>
    <Executeables />
    <Settings>
      <ProfileSetting>
        <SettingNameInfo>Power management mode</SettingNameInfo>
        <SettingID>0x10F9DC83</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Preferred refresh rate</SettingNameInfo>
        <SettingID>0x20906D86</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Threaded optimization</SettingNameInfo>
        <SettingID>0x20C1221E</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Texture filtering - Quality</SettingNameInfo>
        <SettingID>0x00CE2691</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Texture filtering - Anisotropic filter optimization</SettingNameInfo>
        <SettingID>0x00E73211</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>FXAA - Enable</SettingNameInfo>
        <SettingID>0x1034CB89</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Antialiasing - Gamma correction</SettingNameInfo>
        <SettingID>0x00B2C757</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Antialiasing - Mode</SettingNameInfo>
        <SettingID>0x10D773D2</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Antialiasing - Setting</SettingNameInfo>
        <SettingID>0x10D773D3</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Triple buffering</SettingNameInfo>
        <SettingID>0x20FDD1F9</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Vertical Sync</SettingNameInfo>
        <SettingID>0x20A29055</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>OpenGL GDI compatibility</SettingNameInfo>
        <SettingID>0x20D09251</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Low Latency Mode</SettingNameInfo>
        <SettingID>0x10835000</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Multi-Frame Sampled AA (MFAA)</SettingNameInfo>
        <SettingID>0x10E763B4</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Frame Rate Limiter</SettingNameInfo>
        <SettingID>0x10834FEE</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Maximum pre-rendered frames</SettingNameInfo>
        <SettingID>0x20EA77A8</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
    </Settings>
  </Profile>
  <Profile>
    <ProfileName>Counter-strike 2</ProfileName>
    <Executeables>cs2.exe;</Executeables>
    <Settings>
      <ProfileSetting>
        <SettingNameInfo>Power management mode</SettingNameInfo>
        <SettingID>0x10F9DC83</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Image Sharpening</SettingNameInfo>
        <SettingID>0x10931F09</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Anisotropic filtering mode</SettingNameInfo>
        <SettingID>0x00D55B92</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Vertical Sync</SettingNameInfo>
        <SettingID>0x20A29055</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Antialiasing - Gamma correction</SettingNameInfo>
        <SettingID>0x00B2C757</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Antialiasing - Mode</SettingNameInfo>
        <SettingID>0x10D773D2</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Antialiasing - Setting</SettingNameInfo>
        <SettingID>0x10D773D3</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Triple buffering</SettingNameInfo>
        <SettingID>0x20FDD1F9</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Texture filtering - Quality</SettingNameInfo>
        <SettingID>0x00CE2691</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Texture filtering - Negative LOD bias</SettingNameInfo>
        <SettingID>0x0019BB68</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Texture filtering - Trilinear optimization</SettingNameInfo>
        <SettingID>0x00E73211</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>OpenGL GDI compatibility</SettingNameInfo>
        <SettingID>0x20D09251</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Maximum pre-rendered frames</SettingNameInfo>
        <SettingID>0x20EA77A8</SettingID>
        <SettingValue>0x00000001</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
      <ProfileSetting>
        <SettingNameInfo>Frame Rate Limiter</SettingNameInfo>
        <SettingID>0x10834FEE</SettingID>
        <SettingValue>0x00000000</SettingValue>
        <ValueType>Dword</ValueType>
      </ProfileSetting>
    </Settings>
  </Profile>
</ArrayOfProfile>
'@

    try {
        Write-Status "Скачивание NVIDIA Profile Inspector..." -Type Info

        # Clean up previous
        if (Test-Path $npiZip) { Remove-Item $npiZip -Force }
        if (Test-Path $npiDir) { Remove-Item $npiDir -Recurse -Force }

        # Download NPI
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $npiUrl = "https://github.com/Orbmu2k/nvidiaProfileInspector/releases/download/2.4.0.4/nvidiaProfileInspector.zip"
        Invoke-WebRequest -Uri $npiUrl -OutFile $npiZip -UseBasicParsing -TimeoutSec 30
        Write-Status "NPI скачан" -Type Success

        # Extract
        Expand-Archive -Path $npiZip -DestinationPath $npiDir -Force
        Write-Status "NPI распакован в $npiDir" -Type Success

        # Save profile
        $profilePath = Join-Path $npiDir "gmotia_cs2_profile.nip"
        $npiProfile | Out-File -FilePath $profilePath -Encoding unicode -Force

        # Apply profile
        if (Test-Path $npiExe) {
            $proc = Start-Process -FilePath $npiExe -ArgumentList "-import `"$profilePath`"" -Wait -NoNewWindow -PassThru -ErrorAction Stop
            if ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq $null) {
                Write-Status "Профиль NVIDIA применён (глобальный + CS2)" -Type Success
            } else {
                Write-Status "NPI вернул код: $($proc.ExitCode)" -Type Error
            }
        } else {
            Write-Status "nvidiaProfileInspector.exe не найден после распаковки" -Type Error
        }

        $script:Results += [PSCustomObject]@{Module="NVIDIA Settings"; Status="+"}
    } catch {
        Write-Status "Ошибка: $($_.Exception.Message)" -Type Error
        Write-Status "Нет интернета или NVIDIA не установлена — пропуск модуля." -Type Skip
        $script:Results += [PSCustomObject]@{Module="NVIDIA Settings"; Status="X"}
    } finally {
        # Cleanup
        if (Test-Path $npiZip) { Remove-Item $npiZip -Force -ErrorAction SilentlyContinue }
    }
} else {
    Write-Status "Пропущено" -Type Skip
    $script:Results += [PSCustomObject]@{Module="NVIDIA Settings"; Status="~"}
}

# ═══════════════════════════════════════════════════════════════
#  BLOCK 18: SUMMARY & FINISH
# ═══════════════════════════════════════════════════════════════

Write-Host ""
Write-Host ""
Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "  ║          GMOTIA OPTIMIZE — РЕЗУЛЬТАТЫ           ║" -ForegroundColor Cyan
Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Cyan
Write-Host ""

# Print results table
Write-Host "  ┌─────────────────────────────┬──────────┐" -ForegroundColor DarkGray
Write-Host "  │ Модуль                      │ Статус   │" -ForegroundColor DarkGray
Write-Host "  ├─────────────────────────────┼──────────┤" -ForegroundColor DarkGray

foreach ($r in $script:Results) {
    $moduleName = $r.Module.PadRight(27)
    $statusStr = $r.Status.PadRight(8)
    $color = switch ($r.Status) {
        "+" { "Green" }
        "X" { "Red" }
        "~" { "Yellow" }
        default { "White" }
    }
    Write-Host "  │ " -ForegroundColor DarkGray -NoNewline
    Write-Host "$moduleName" -ForegroundColor White -NoNewline
    Write-Host " │ " -ForegroundColor DarkGray -NoNewline
    Write-Host "$statusStr" -ForegroundColor $color -NoNewline
    Write-Host " │" -ForegroundColor DarkGray
}

Write-Host "  └─────────────────────────────┴──────────┘" -ForegroundColor DarkGray
Write-Host ""

$applied = ($script:Results | Where-Object { $_.Status -eq "+" } | Measure-Object).Count
$skipped  = ($script:Results | Where-Object { $_.Status -eq "~" } | Measure-Object).Count
$failed   = ($script:Results | Where-Object { $_.Status -eq "X" } | Measure-Object).Count

Write-Host "  Применено: $applied  |  Пропущено: $skipped  |  Ошибки: $failed" -ForegroundColor White
Write-Host ""

Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Yellow
Write-Host "  ║  Рекомендуется ПЕРЕЗАГРУЗИТЬ компьютер для      ║" -ForegroundColor Yellow
Write-Host "  ║  применения всех изменений.                     ║" -ForegroundColor Yellow
Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Yellow
Write-Host ""

# Check if backup was created
$backupDirs = Get-ChildItem -Path $PSScriptRoot -Directory -Filter "GMOTIA-Backup-*" -ErrorAction SilentlyContinue
if ($backupDirs) {
    $latestBackup = $backupDirs | Sort-Object Name -Descending | Select-Object -First 1
    Write-Host "  [i] Бэкап реестра: $($latestBackup.FullName)" -ForegroundColor Cyan
    Write-Host "  [i] Точка восстановления: 'GMOTIA Optimize Backup'" -ForegroundColor Cyan
    Write-Host "  [i] Для отката: Панель управления > Восстановление > Запуск восстановления" -ForegroundColor Cyan
    Write-Host ""
}

Write-Host "  Спасибо за использование GMOTIA Optimize!" -ForegroundColor Magenta
Write-Host "  github.com/gmotia | Based on CyberX (ios1ph) settings" -ForegroundColor DarkGray
Write-Host ""

Read-Host "  Нажмите Enter для выхода"
