# Ярлык «Обновить агента» и тул mentor_update: git fetch --tags -> checkout последнего тега ->
# Node и pi к версиям из versions.json -> pi install -> шаблон рабочей папки -> мост.
# UTF-8 с BOM, PowerShell 5.1+. Без `exit`.
param([switch]$NoPause)

$ErrorActionPreference = 'Stop'
$global:ProgressPreference = 'SilentlyContinue'
function Get-CommonPath {
	# Общая библиотека: после переезда в pi_home (T2008) update.ps1 стоит в app\profiles\roman, а checkout
	# посреди обновления может сменить раскладку — путь считаем заново, а не запоминаем один раз.
	foreach ($d in @($PSScriptRoot, (Join-Path (Split-Path -Parent $PSScriptRoot) 'profiles\roman'), (Join-Path (Join-Path $PSScriptRoot 'profiles') 'roman'))) {
		$f = Join-Path $d 'lib\win\common.ps1'
		if (Test-Path -LiteralPath $f) { return $f }
	}
	throw 'не нашёл lib\win\common.ps1'
}
$common = Get-CommonPath
. $common
Set-Utf8Console
$null = Start-MmLog 'update'

function Invoke-MentorUpdate {
	$p = Get-MmPaths
	Write-MmHost ''
	Write-MmHost 'Обновление агента' 'Cyan'
	$r = Update-MentorApp -AppDir $p.App
	if ($r.Changed) { Write-MmHost "Версия: $($r.From) -> $($r.To)" } else { Write-MmHost "Версия $($r.To): $($r.Note)." }
	# checkout мог заменить common.ps1, versions.json и даже раскладку (music_mentor -> pi_home) — перечитываем.
	. (Get-CommonPath)
	$p = Get-MmPaths
	$versions = Read-MmVersions $p.Pkg
	Write-MmHost ("Версии из versions.json: pi {0}, Node {1}+" -f $versions.Pi, $versions.Node)
	$null = Ensure-MmPiRuntime -Root $p.Root -Versions $versions
	Update-SessionPath
	$piCmd = Join-Path $p.Npm 'pi.cmd'
	if (-not (Test-Path -LiteralPath $piCmd)) { $c = Get-Command pi -ErrorAction SilentlyContinue; if ($c) { $piCmd = $c.Source } else { throw 'не нашёл pi' } }
	# Перенос music_mentor -> pi_home (T2008): пакет теперь в app\profiles\roman, а в settings.json осталась
	# запись про app (корень pi_home — это профиль oleg, он Роману не нужен). Убираем её, pi install ниже добавит новую.
	if ($p.Pkg -ne $p.App) {
		$n = Remove-PiPackageEntry -SettingsPath $p.Settings -Dir $p.App
		if ($n -gt 0) { Write-MmHost '  пакет агента переехал в profiles\roman: старую запись убрал' }
	}
	Write-MmHost 'pi install'
	$old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
	try { $piOut = & $piCmd install $p.Pkg 2>&1 } finally { $ErrorActionPreference = $old }
	foreach ($l in @($piOut)) { Write-MmHost "  $l" }
	if ($LASTEXITCODE -ne 0) { throw "pi install закончился кодом $LASTEXITCODE" }
	# Настройки pi (модель, скрытые мысли и т.п.) — тоже наши: новые версии приносят новые поля.
	# shellPath не передаём: Set-PiSettings его не трогает, остаётся выбор установщика.
	Set-PiSettings -Path $p.Settings -Workspace $p.Workspace
	# Шаблон рабочей папки: файлы агента (AGENTS.md, скиллы) заменяются, файлы ученика
	# (learner/, notes/) только досоздаются — правки ученика не теряются.
	$ws = Copy-WorkspaceTemplate -Template (Join-Path $p.Pkg 'template') -Workspace $p.Workspace
	Write-MmHost ('  ' + (Format-WorkspaceTemplateResult -Result $ws -Workspace $p.Workspace))
	$lines = Install-Bridge -BridgeSource (Join-Path $p.Pkg 'bridge\MentorBridge') -ProgramData $env:ProgramData -AppData $env:APPDATA -Documents $p.Documents
	foreach ($l in $lines) { Write-MmHost "  $l" }
	# Ярлыки: обновление само приводит их к текущим именам (T1909: «наставник» -> «агент»).
	$wt = Get-Command wt.exe -ErrorAction SilentlyContinue
	foreach ($l in (Write-MmShortcuts -Paths $p -WtPath $(if ($wt) { $wt.Source } else { $null }))) { Write-MmHost "  $l" }
	if ($r.Changed) { Write-MmHost 'Готово. Перезапусти агента, чтобы изменения заработали.' 'Green' } else { Write-MmHost 'Готово.' 'Green' }
	Write-MmHost ("Журнал обновления: {0}" -f (Get-MmLogPath))
}

try {
	Invoke-MentorUpdate
} catch {
	Write-MmHost ''
	Write-MmHost "Обновление не получилось: $($_.Exception.Message)" 'Red'
	Write-MmLog ("обновление: исключение: " + $_.Exception.ToString())
	if ($_.ScriptStackTrace) { Write-MmLog ("обновление: стек: " + $_.ScriptStackTrace) }
	Write-MmHost (Get-MmLogHint) 'Red'
}
if (-not $NoPause) { Write-MmHost ''; $null = Read-Host 'Нажми Enter, чтобы закрыть окно' }
