# Desktop shortcut for music_mentor on Windows 7 (PowerShell 2.0). Opens the mentor's web terminal.
# Clean Win7 has IE8 as the default browser and the terminal is blank there (pilot T1929), so the shortcut
# starts Firefox or Chrome directly when one is installed; otherwise a plain internet shortcut (.url).
# ASCII only: the Russian name is built from code points.
param([string]$Root = (Join-Path $env:LOCALAPPDATA 'music_mentor'))
$codes = 1052,1091,1079,1099,1082,1072,1083,1100,1085,1099,1081,32,1085,1072,1089,1090,1072,1074,1085,1080,1082
$name = -join ($codes | ForEach-Object { [char]$_ })
$desktop = [Environment]::GetFolderPath('Desktop')
$url = (Get-Content -LiteralPath (Join-Path $Root 'mentor_url.txt') | Select-Object -First 1).Trim()
if ($url -notmatch '^https://') { throw 'mentor_url.txt: no https address' }

function Find-Browser {
	foreach ($exe in 'firefox.exe', 'chrome.exe') {
		foreach ($hive in 'HKCU:', 'HKLM:', 'HKLM:\SOFTWARE\Wow6432Node') {
			$key = $hive + '\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\' + $exe
			if ($hive -like '*Wow6432Node') { $key = $hive + '\Microsoft\Windows\CurrentVersion\App Paths\' + $exe }
			$p = (Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue).'(default)'
			if ($p) { $p = $p.Trim('"') }
			if ($p -and (Test-Path -LiteralPath $p)) { return $p }
		}
	}
	return $null
}

# old shortcuts of either kind go away, so the Desktop has exactly one
foreach ($ext in '.url', '.lnk') {
	$old = Join-Path $desktop ($name + $ext)
	if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force }
}

$browser = Find-Browser
$tmpBase = Join-Path ([IO.Path]::GetTempPath()) ('mm_' + [guid]::NewGuid().ToString('N'))
if ($browser) {
	$tmp = $tmpBase + '.lnk'
	$lnk = (New-Object -ComObject WScript.Shell).CreateShortcut($tmp)
	$lnk.TargetPath = $browser
	$lnk.Arguments = '"' + $url + '"'
	$lnk.IconLocation = $browser + ',0'
	$lnk.Save()
	Move-Item -LiteralPath $tmp -Destination (Join-Path $desktop ($name + '.lnk')) -Force
	Write-Host ('    -> ' + $desktop + ' (' + [IO.Path]::GetFileName($browser) + ')')
} else {
	# .url is an ini file; the address is ASCII, so the ANSI code page does not matter
	$tmp = $tmpBase + '.url'
	[IO.File]::WriteAllText($tmp, "[InternetShortcut]`r`nURL=$url`r`n", [Text.Encoding]::ASCII)
	Move-Item -LiteralPath $tmp -Destination (Join-Path $desktop ($name + '.url')) -Force
	Write-Host ('    -> ' + $desktop)
	Write-Host '    Firefox or Chrome not found: install Firefox ESR 115 (Internet Explorer cannot open the mentor),'
	Write-Host '    then run install_win7.cmd again.'
}
