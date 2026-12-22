param([string]$GameRoot = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($GameRoot)
$exe=Join-Path $root 'Prodigal.exe';$data=Join-Path $root 'Prodigal_Data'
$backup=Join-Path $data 'KoreanPatchBackup';$assembly=Join-Path $data 'Managed/Assembly-CSharp.dll'
foreach ($proc in @(Get-Process -Name Prodigal -ErrorAction SilentlyContinue)) { try { if ([string]::Equals($proc.Path,$exe,[StringComparison]::OrdinalIgnoreCase)) { throw '게임을 종료한 후 복원해 주세요.' } } catch { if ($_.Exception.Message -like '*종료*') { throw } } }
$saved=Join-Path $backup 'Assembly-CSharp.dll';$manifest=Join-Path $backup 'installed.json'
if (!(Test-Path -LiteralPath $saved) -or !(Test-Path -LiteralPath $manifest)) { throw '복원할 한글패치 백업을 찾지 못했습니다.' }
$current=(Get-FileHash -LiteralPath $assembly -Algorithm SHA256).Hash
if ($current -ne '62A5372155085BA834DA63F1DF6B578A11BEDB33DAB14836129A28F8A00C852C') { throw '게임 코드 파일이 설치 이후 변경되어 자동 복원을 중단했습니다.' }
$items=Get-Content -LiteralPath $manifest -Raw -Encoding UTF8 | ConvertFrom-Json
Copy-Item -LiteralPath $saved -Destination $assembly -Force
foreach($item in $items){$p=Join-Path $data $item.destination;if(Test-Path -LiteralPath $p){if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -eq $item.hash){Remove-Item -LiteralPath $p -Force}else{Write-Warning "변경된 파일을 남겨 두었습니다: $($item.destination)"}}}
Remove-Item -LiteralPath $backup -Recurse -Force
Write-Host '원본 게임 코드가 복원되었습니다.'
