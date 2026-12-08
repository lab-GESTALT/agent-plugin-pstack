#!/usr/bin/env pwsh
# 把本仓库的 pstack skills 镜像到本机 Magpie 库，并让各 agent 跟上。
#
# 由 .git/hooks/post-checkout 调用，也可手动跑：
#   pwsh -NoProfile -File sync-local.ps1
#
# 幂等：HEAD 与上次同步记录相同就跳过。库里别的 skill 不动——
# 只镜像 plugins/pstack/skills 下的同名目录。

$ErrorActionPreference = 'Stop'

$repo = $PSScriptRoot
$src = Join-Path $repo 'plugins/pstack/skills'
$lib = Join-Path $HOME '.config/magpie/library/skills'
$stamp = Join-Path $HOME '.config/magpie/library/.pstack-sync-head'

if (-not (Test-Path $src)) {
  throw "找不到 pstack skills 目录：$src"
}

if (-not (Test-Path $lib)) {
  Write-Output '跳过：本机没有 Magpie 库'
  exit 0
}

$head = (& git -C $repo rev-parse HEAD).Trim()
$last = if (Test-Path $stamp) { (Get-Content $stamp -Raw).Trim() } else { '' }

if ($head -eq $last) {
  Write-Output "已是最新：$head"
  exit 0
}

$synced = 0
foreach ($d in Get-ChildItem $src -Directory) {
  $target = Join-Path $lib $d.Name
  # /MIR 让该 skill 目录与仓库完全一致；不要对整个 skills 目录 /MIR，
  # 那会删掉库里其他来源的技能。
  robocopy $d.FullName $target /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -ge 8) {
    throw "robocopy 失败（$($d.Name)）：exit $LASTEXITCODE"
  }
  $synced++
}

if ($null -eq (Get-Command magpie -ErrorAction SilentlyContinue)) {
  Write-Output "已镜像 $synced 个技能到 Magpie 库，但找不到 magpie 命令，agent 侧未刷新"
  Set-Content -Path $stamp -Value $head -Encoding utf8
  exit 0
}

& magpie library sync | Out-Null
if ($LASTEXITCODE -ne 0) {
  throw "magpie library sync 失败：exit $LASTEXITCODE"
}

Set-Content -Path $stamp -Value $head -Encoding utf8
Write-Output "pstack -> 本机 agent：已镜像 $synced 个技能并刷新，HEAD $head"
