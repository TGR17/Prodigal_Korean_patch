param([string]$GameRoot = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = 'Stop'
$originalHash = '4ECCE114EC1935BCA74C6A29709D1E95D15C0C1BFA4F6CDCBCBF810B7FECCCBE'
$patchedHash = '62A5372155085BA834DA63F1DF6B578A11BEDB33DAB14836129A28F8A00C852C'
$root = [IO.Path]::GetFullPath($GameRoot)
$exe = Join-Path $root 'Prodigal.exe'
$data = Join-Path $root 'Prodigal_Data'
$managed = Join-Path $data 'Managed'
$assembly = Join-Path $managed 'Assembly-CSharp.dll'
$backup = Join-Path $data 'KoreanPatchBackup'
if (!(Test-Path -LiteralPath $exe) -or !(Test-Path -LiteralPath $assembly)) { throw 'Prodigal.exe와 게임 데이터가 있는 폴더에서 실행해 주세요.' }
foreach ($proc in @(Get-Process -Name Prodigal -ErrorAction SilentlyContinue)) {
 try { if ([string]::Equals($proc.Path,$exe,[StringComparison]::OrdinalIgnoreCase)) { throw '게임을 종료한 후 설치해 주세요.' } } catch { if ($_.Exception.Message -like '*종료*') { throw } }
}
$currentHash = (Get-FileHash -LiteralPath $assembly -Algorithm SHA256).Hash
if ($currentHash -ne $originalHash) { throw "지원하는 원본 게임 파일과 다릅니다. 설치를 중단했습니다. 현재 SHA256: $currentHash" }
if (Test-Path -LiteralPath $backup) { throw '기존 한글패치 백업이 있습니다. 먼저 복원을 실행해 주세요.' }
$bytes = [IO.File]::ReadAllBytes($assembly)
$delta = [IO.File]::OpenRead((Join-Path $PSScriptRoot 'payload/assembly.delta'))
$reader = [IO.BinaryReader]::new($delta)
$output = [IO.MemoryStream]::new()
try {
 if ([Text.Encoding]::ASCII.GetString($reader.ReadBytes(4)) -ne 'PKD1') { throw '패치 파일 형식이 올바르지 않습니다.' }
 $length = $reader.ReadUInt32(); $count = $reader.ReadUInt32()
 for ($i=0; $i -lt $count; $i++) {
  $kind=$reader.ReadByte()
  if ($kind -eq 0) { $offset=$reader.ReadUInt32();$len=$reader.ReadUInt32();if ([long]$offset+$len -gt $bytes.Length) { throw '패치 범위 오류' };$output.Write($bytes,[int]$offset,[int]$len) }
  elseif ($kind -eq 1) { $len=$reader.ReadUInt32();$chunk=$reader.ReadBytes([int]$len);if ($chunk.Length -ne $len) { throw '패치 파일이 손상되었습니다.' };$output.Write($chunk,0,$chunk.Length) }
  else { throw '알 수 없는 패치 명령입니다.' }
 }
 if ($output.Length -ne $length) { throw '패치 결과 크기가 맞지 않습니다.' }
 $sha=[Security.Cryptography.SHA256]::Create()
 try { $actual=([BitConverter]::ToString($sha.ComputeHash($output.ToArray()))).Replace('-','') } finally { $sha.Dispose() }
 if ($actual -ne $patchedHash) { throw '패치 결과 검증에 실패했습니다.' }
 $newAssembly=$output.ToArray()
} finally { $reader.Dispose();$output.Dispose() }
$payload=Join-Path $PSScriptRoot 'payload'
$manifest=Get-Content -LiteralPath (Join-Path $payload 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach($item in $manifest) {
 $source=Join-Path $payload $item.source
 if (!(Test-Path -LiteralPath $source) -or (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $item.hash) { throw "패치 파일 검증 실패: $($item.source)" }
}
New-Item -ItemType Directory -Path $backup | Out-Null
try {
 Copy-Item -LiteralPath $assembly -Destination (Join-Path $backup 'Assembly-CSharp.dll')
 $installed=@()
 foreach($item in $manifest) {
  $dest=Join-Path $data $item.destination
  if (Test-Path -LiteralPath $dest) { throw "이미 존재하는 파일이 있습니다: $dest" }
 }
 foreach($item in $manifest) {
  $dest=Join-Path $data $item.destination
  Copy-Item -LiteralPath (Join-Path $payload $item.source) -Destination $dest
  $installed+=@{destination=$item.destination;hash=$item.hash}
 }
 [IO.File]::WriteAllBytes($assembly,$newAssembly)
 $installed | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $backup 'installed.json') -Encoding UTF8
 Write-Host '한글패치 설치가 완료되었습니다.'
} catch {
 Copy-Item -LiteralPath (Join-Path $backup 'Assembly-CSharp.dll') -Destination $assembly -Force
 foreach($item in $installed) { $dest=Join-Path $data $item.destination;if(Test-Path -LiteralPath $dest){Remove-Item -LiteralPath $dest -Force} }
 Remove-Item -LiteralPath $backup -Recurse -Force
 throw
}
