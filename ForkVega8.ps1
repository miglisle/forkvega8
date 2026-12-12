# Fork Vega 8 - painel grafico e launcher da runtime VIctory para iGPU AMD Vega.
# Nao mexe em nenhum arquivo do jogo. So edita:
#   ForkVega8\config.json                       (opcoes de inicio; a runtime e iniciada por este app)
#   %LOCALAPPDATA%\victory-rx580\modmenu.json   (efeitos, distancias e luz que o menu Numpad 0 aplica ao abrir o jogo)
#   %LOCALAPPDATA%\victory-rx580\skip.txt       (lista de efeitos que a runtime le ao vivo)
# Antes de salvar faz backup de cada um em ForkVega8\backups\<data>.
param([string]$TestDir = '', [switch]$Play, [switch]$Shot, [switch]$WatchTest, [string]$FakeVictory = '')
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture

# A runtime vem junto: runtime\victory.exe, modmenu\, trainer\ e rx580\skip ao lado deste script.
# O caminho do jogo fica em caminhos.json (perguntado na primeira vez).
$AppDir  = $PSScriptRoot
$DataDir = Join-Path $env:LOCALAPPDATA 'ForkVega8'
$PathsFile = Join-Path $AppDir 'caminhos.json'
$paths = if (Test-Path $PathsFile) { Get-Content $PathsFile -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null }
$GameExe = if ($paths -and $paths.Jogo) { $paths.Jogo } else { Join-Path (Split-Path $AppDir) 'gta\game_scarlett_master.exe' }
if (-not $TestDir -and -not (Test-Path (Join-Path $AppDir 'runtime\victory.exe'))) {
  [Windows.Forms.MessageBox]::Show("Nao achei runtime\victory.exe ao lado do app.`nExtraia o zip inteiro numa pasta e abra de la.",'Fork Vega 8') | Out-Null; exit 1
}
if (-not $TestDir -and -not (Test-Path $GameExe)) {
  $d = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Escolha o executavel do jogo (game_scarlett_master.exe)'; Filter = 'Executavel|*.exe' }
  if ($d.ShowDialog() -ne 'OK') { exit 1 }; $GameExe = $d.FileName
}
# Pastas de logs, cache de shaders e dados da runtime; victory-rx580 e onde o menu Numpad 0 guarda o estado.
if (-not $TestDir) {
  foreach ($d in (Join-Path $DataDir 'logs'), (Join-Path $DataDir 'cache'), (Join-Path $DataDir 'data'), (Join-Path $env:LOCALAPPDATA 'victory-rx580')) { New-Item -ItemType Directory -Force $d | Out-Null }
  [IO.File]::WriteAllText($PathsFile, (@{ Jogo = $GameExe } | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
}
$State        = Join-Path $env:LOCALAPPDATA 'victory-rx580'
$MenuFile     = Join-Path $State 'modmenu.json'
$SkipFile     = Join-Path $State 'skip.txt'
$SkipDir      = Join-Path $AppDir 'rx580\skip'
$BackupRoot   = Join-Path $PSScriptRoot 'backups'
if ($TestDir) { $State = $TestDir; $MenuFile = Join-Path $TestDir 'modmenu.json'; $SkipFile = Join-Path $TestDir 'skip.txt'; $BackupRoot = Join-Path $TestDir 'backups' }

# ---------- o que o app oferece ----------
# Efeitos (grupos de shaders). Rate: 0 = ligado, 2 = a cada 2 frames, 4 = a cada 4 frames, 1 = desligado.
$Groups = @(
  @('fog','Nuvens e neblina (tudo)','Desligado: ceu limpo, ganho grande de FPS'),
  @('cableshadow','Sombra dos fios de luz','Desligado: um pouco mais rapido'),
  @('fogvol','Neblina no chao','Desligado: mais rapido, pode deixar manchas'),
  @('cloudbake','Dados das nuvens + luz do ceu','Desligado: nuvens param de mexer'),
  @('sptrace','Luz refletida da tela: ray trace','Desligado: imagem quase igual'),
  @('sprays','Luz refletida da tela: preparo','Desligado: imagem quase igual'),
  @('spfilter','Luz refletida da tela: filtro','Desligado: personagem brilha a noite'),
  @('spinject','Luz refletida da tela: inject','Desligado: carroceria some as vezes'),
  @('probegather','Luz do mundo: coleta','Ligado: luz mais natural em interiores'),
  @('probes','Luz do mundo (tudo)','Desligado: sombras chapadas'),
  @('refl','Reflexos (espelho e vidro)','Desligado: sem ganho, pode borrar'),
  @('dof','Desfoque, lente, brilho da pele','Desligado: sem ganho de FPS'),
  @('water','Simulacao da agua','Desligado: quebra cabelo e mar'),
  @('shadow','Sombras','Desligado: fica errado'),
  @('ao','Oclusao de ambiente (AO)','Cantos escuros suaves'),
  @('farshadow','Sombras distantes','Sombras longe'),
  @('rt','RT resolve','Ultima etapa da luz com ray tracing'),
  @('hzbcpu','Imagem de oclusao (CPU)','Teste de objetos sumindo'),
  @('hzb','Mapa de oclusao (tudo)','Desligado: pele escura (so teste)'),
  @('cullprev','Culling do frame anterior','Teste de objetos sumindo'),
  @('killfx','Efeito de tela de morte','Pode crashar: desligado e mais seguro'),
  @('bloodcut','Corte de sangue','Pode crashar'),
  @('blooddecal','Manchas de sangue','Pode crashar'),
  @('ptfxhit','Particulas de impacto','Pode crashar')
)
$DefaultOff = 'cableshadow','fogvol','cloudbake','farshadow','rt','killfx'

# Valores do menu: chave, pagina, nome, passos, padrao, nome ao vivo (para skip.txt) ou $null
function S { param($k,$p,$n,$steps,$def,$live) [pscustomobject]@{Key=$k;Page=$p;Name=$n;Steps=$steps;Def=$def;Live=$live} }
$Vals = @(
  (S lod      'Distancia' 'Distancia dos detalhes (objetos)' @(0.05,0.1,0.15,0.25,0.35,0.5,0.75,1,1.5) '1' 'lod_scale'),
  (S small    'Distancia' 'Esconder objetos pequenos longe (maior = esconde mais)' @(0.5,1,1.5,2,2.5,3.5,5,7) '3.5' 'small_cull'),
  (S veh      'Distancia' 'Simplificar carros longe (maior = mais simples)' @(0,0.5,1,1.5,2,3) '1.5' 'veh_cut'),
  (S treeq    'Distancia' 'Qualidade das arvores (0 baixo - 3 ultra)' @(0,1,2,3) '0' $null),
  (S impq     'Distancia' 'Arvores distantes / imposters (0 - 3)' @(0,1,2,3) '0' $null),
  (S w_skyline  'Mundo' 'Silhueta da cidade longe' @(0,0.01,0.05,0.25,0.5,1,2) 'x1' $null),
  (S w_objects  'Mundo' 'Arvores e props (distancia extra)' @(0.1,0.25,0.5,0.75,1,1.5,2) 'x1' $null),
  (S w_vehicles 'Mundo' 'Carros (distancia)' @(0.1,0.25,0.5,0.75,1,1.5,2) 'x1' $null),
  (S w_lights   'Mundo' 'Luzes (distancia)' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S w_groupb   'Mundo' 'Chao e rua (teste)' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S w_groupd   'Mundo' 'Grupo de detalhe D (teste)' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S w_groupe   'Mundo' 'Grupo de detalhe E (teste)' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S ambient  'Imagem' 'Luz ambiente (sombras mais claras)' @(0.3,0.6,0.8,1,1.3,1.6,2,3) '1' 'ambient'),
  (S texmax   'Imagem' 'Limite de tamanho de textura (1 = sem limite)' @(1,256,512,1024,2048,4096) '1' 'texmax'),
  (S shade    'Imagem' 'Sombreamento de dobras' @(0,0.3,0.6,1) '1' 'shade'),
  (S sharpen  'Imagem' 'Nitidez' @(0,0.3,0.6,0.95,1.3) '0' 'sharpen'),
  (S fpscap   'Imagem' 'Limite de FPS (0 = sem limite)' @(0,20,25,30,60,90,144) '0' 'fpscap'),
  (S step     'Jogo' 'Velocidade do jogo com FPS baixo (ms)' @(67,100,125,200) '125' $null),
  (S smooth   'Jogo' 'Movimento suave (1 = ligado)' @(0,1) '1' $null),
  (S max_frame_dt 'Jogo' 'Limite da fisica de barcos (ms, 0 = off)' @(0,33,50) '0' 'max_frame_dt'),
  (S nonlasting_wait 'Jogo' 'Objetos faltando x travadas (ms)' @(50,100,250,500,1000,2000,5000) '50' 'nonlasting_wait'),
  (S pipeprep_bg 'Jogo' 'Preparar shaders em segundo plano' @(0,1) '1' 'pipeprep_bg'),
  (S audio    'Jogo' 'Som (0 = off, economiza CPU)' @(0,1) '1' 'audio'),
  (S fps_wave 'Boost' 'FPS boost' @(1,0) '1' 'fps_wave'),
  (S shader_replace 'Boost' 'Shaders reescritos (nuvem, neblina, luz)' @(0,1) '1' 'shader_replace'),
  (S tables_fast 'Boost' 'Tabelas de descritores rapidas' @(0,1) '1' 'tables_fast'),
  (S frame_view_cache 'Boost' 'Cache de views por frame' @(0,1) '1' 'frame_view_cache'),
  (S placed_buf_fast 'Boost' 'Views de buffer rapidas' @(0,1) '1' 'placed_buf_fast'),
  (S view_cache_fine 'Boost' 'Cache de views fino' @(0,1) '1' 'view_cache_fine'),
  (S ambient_fast 'Boost' 'Luz ambiente rapida' @(0,1) '1' 'ambient_fast'),
  (S half_shadow 'Boost' 'Mapas de sombra a meia taxa (pisca)' @(0,1) '0' 'half_shadow'),
  (S clamp_fits 'Boost' 'Caminho rapido indireto' @(0,1) '1' 'clamp_fits'),
  (S residency_priority 'Boost' 'Prioridade de memoria de video' @(0,1) '1' 'residency_priority'),
  (S tex_pace 'Boost' 'Envio de texturas espacado' @(0,1) '1' 'tex_pace'),
  (S lut_sampler_fix 'Boost' 'Correcao de faixas de cor' @(0,1) '1' 'lut_sampler_fix'),
  (S trim_backoff 'Boost' 'Pausa nas limpezas de memoria' @(0,1) '1' 'trim_backoff'),
  (S floor_gloss_fix 'Boost' 'Correcao de brilho em interiores' @(0,1) '1' 'floor_gloss_fix'),
  (S ambient_safe 'Boost' 'Protecao contra tela preta' @(0,1) '1' 'ambient_safe'),
  (S ui_plane_fallback 'Boost' 'Plano B do menu (tela cinza)' @(0,1) '1' 'ui_plane_fallback')
)

# ---------- inicio da runtime ----------
$BaseEnvFile = Join-Path $PSScriptRoot 'base_env.txt'
$ConfigFile  = Join-Path $PSScriptRoot 'config.json'
$ProfileDir  = Join-Path $PSScriptRoot 'perfis'
$VictoryExe  = Join-Path $AppDir 'runtime\victory.exe'
if ($FakeVictory) { $VictoryExe = $FakeVictory }
$ErrLog = Join-Path $PSScriptRoot 'erros.log'
function Write-Err($where, $err) { try { Add-Content $ErrLog ("{0} [{1}] {2}`r`n{3}" -f (Get-Date -Format 'HH:mm:ss'), $where, $err, $err.ScriptStackTrace) } catch {} }
$SunPatchAddrs = '0x5705b63','0x97dc50','0xcc146b','0x1ce8bb7','0x5ad0b19','0x22436f4','0x5ad0a73','0x5ad0a87','0x5ad0a66','0x5ad09fd','0xcc1a8c','0x2243775'

# Opcoes de inicio: chave, pagina, nome, nota, tipo (choice|toggle), valores, padrao
function O { param($k,$p,$n,$note,$vals,$def,$names) [pscustomobject]@{Key=$k;Page=$p;Name=$n;Note=$note;Vals=$vals;Def=$def;Names=$names} }
$Opts = @(
  (O Output 'Tela' 'Resolucao da janela' 'Tamanho final da imagem' @('1152x648','1280x720','1366x768','1600x900','1664x936','1920x1080') '1664x936'),
  (O Scale 'Tela' 'Escala 3D' 'Quanto da resolucao o jogo desenha. 0.5 = metade' @('0.5','0.6','0.67','0.75','0.85','1.0') '0.5'),
  (O Aniso 'Tela' 'Filtro anisotropico' 'Chao nitido de longe, quase nao pesa' @('1','2','4','8','16') '2'),
  (O Sun 'Tela' 'Sombras do sol' 'Sombras dinamicas do sol' @('0','1') '0' @('Desligado','Ligado')),
  (O Hud 'Tela' 'Painel de FPS (F3)' 'Basico = so FPS e ms. Completo = com draws, GPU e grafico' @('basic','full','off') 'basic' @('Basico','Completo','Desligado')),
  (O Audio 'Jogo' 'Som' 'Desligado economiza um pouco de CPU' @('1','0') '1' @('Ligado','Desligado')),
  (O Trainer 'Jogo' 'Trainer (F4)' '' @('1','0') '1' @('Ligado','Desligado')),
  (O MouseClip 'Jogo' 'Prender mouse na janela' '' @('0','1') '0' @('Desligado','Ligado')),
  (O Warm 'Jogo' 'Preparar shaders antes de jogar' 'Compila os shaders antes de abrir o jogo. Abre mais devagar, trava menos' @('1','0') '1' @('Ligado','Desligado')),
  (O Menu 'Jogo' 'Abrir menu Numpad 0 junto' 'Precisa estar ligado para Efeitos/Distancia/Mundo valerem' @('1','0') '1' @('Ligado','Desligado')),
  (O Priority 'Desempenho' 'Prioridade do processo' 'Acima do normal ajuda um pouco quando o PC tem outras coisas abertas' @('normal','above') 'normal' @('Normal','Acima do normal')),
  (O Thin 'Desempenho' 'Threads de traducao' 'Threads que traduzem os comandos de desenho. Padrao: 8' @('4','6','8','10','12','16') '8'),
  (O Record 'Desempenho' 'Threads de gravacao' 'Padrao: 6' @('2','4','6','8') '6'),
  (O Land 'Desempenho' 'Threads de copia' 'Padrao: 3' @('1','2','3','4','6') '3'),
  (O Window 'Desempenho' 'Janela de memoria (KB)' 'Menor = menos RAM duplicada. 64 foi o que mais aguentou no seu PC' @('64','128','256','512') '64'),
  (O CardBuf 'Desempenho' 'Copias de buffer na GPU (MB) - EXPERIMENTAL' 'Maior = a CPU compara menos memoria por frame, mas usa mais VRAM (pode crashar). Base: 128' @('128','256','512') '128')
)

$Presets = [ordered]@{
  'Vega 8 estavel'    = @{ Cfg=@{Scale='0.5';Sun='0';Aniso='4';Priority='above';Thin='8';Record='6';Land='3';Window='64';CardBuf='128'}; Groups=@{fog=0;cableshadow=1;fogvol=1;cloudbake=1;sptrace=0;sprays=0;farshadow=1;rt=1;killfx=1;bloodcut=1;blooddecal=1;ptfxhit=1}; Vals=@{lod=0.25;small=5;veh=3;treeq=0;impq=0;w_skyline=0.5;w_objects=0.5;w_vehicles=0.5;w_lights=0.5} }
  'Desempenho maximo' = @{ Cfg=@{Scale='0.5';Sun='0';Aniso='2'}; Groups=@{fog=1;cableshadow=1;fogvol=1;cloudbake=1;sptrace=1;sprays=1;farshadow=1;rt=1;killfx=1}; Vals=@{lod=0.25;small=5;veh=2;treeq=0;impq=0} }
  'Equilibrado'       = @{ Cfg=@{Scale='0.5';Sun='0';Aniso='4'}; Groups=@{fog=0;cableshadow=1;fogvol=1;cloudbake=1;sptrace=1;sprays=1;farshadow=1;rt=1;killfx=1}; Vals=@{lod=1;small=3.5;veh=1.5;treeq=1;impq=1} }
  'Qualidade'         = @{ Cfg=@{Scale='0.75';Sun='1';Aniso='8'}; Groups=@{fog=0;cableshadow=0;fogvol=0;cloudbake=0;sptrace=0;sprays=0;farshadow=0;rt=1;killfx=1}; Vals=@{lod=1.5;small=1;veh=0.5;treeq=3;impq=3} }
}

# ---------- leitura ----------
function Read-Json($f) { if (Test-Path $f) { Get-Content $f -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null } }
function Write-Json($f, $o) { [IO.File]::WriteAllText($f, ($o | ConvertTo-Json -Depth 30), (New-Object Text.UTF8Encoding $false)) }
function Get-P($o,$k,$d) { if ($o -and $o.PSObject.Properties[$k]) { $o.$k } else { $d } }
function Set-P($o,$k,$v) { if ($o.PSObject.Properties[$k]) { $o.$k = $v } else { $o | Add-Member -NotePropertyName $k -NotePropertyValue $v } }
$menu = Read-Json $MenuFile
if (-not $menu) { $menu = [pscustomobject]@{ Skip=[pscustomobject]@{}; Val=[pscustomobject]@{}; Rate=[pscustomobject]@{}; En=$false; Lang='pt'; Done=@() } }
if (-not (Test-Path $BaseEnvFile)) { [Windows.Forms.MessageBox]::Show("Falta $BaseEnvFile"); exit 1 }
$baseEnv = [ordered]@{}; foreach ($l in Get-Content $BaseEnvFile) { $i = $l.IndexOf('='); if ($i -gt 0) { $baseEnv[$l.Substring(0,$i)] = $l.Substring($i+1).Replace('{LOCALAPPDATA}', $env:LOCALAPPDATA).Replace('{APP}', $AppDir).Replace('{DATA}', $DataDir) } }
$cfg = Read-Json $ConfigFile
if (-not $cfg) { $cfg = [pscustomobject]@{} }
# configs da versao anterior (booleanos)
foreach ($k in 'Sun','Audio','Trainer','MouseClip','Menu') { $v = Get-P $cfg $k $null; if ($v -is [bool]) { Set-P $cfg $k ([string][int]$v) } }
if ($null -eq (Get-P $cfg 'Extra' $null)) { Set-P $cfg 'Extra' 'VICTORY_XMEM_COMMIT=1;VICTORY_INPLACE=1;VICTORY_INPLACE_VIEWS=1;VICTORY_INPLACE_SECTIONS_MB=512' }

# ---------- visual ----------
$C = @{ Bg=[Drawing.Color]::FromArgb(15,16,20); Side=[Drawing.Color]::FromArgb(21,22,28); Card=[Drawing.Color]::FromArgb(27,29,36); CardHi=[Drawing.Color]::FromArgb(34,37,46)
        Fg=[Drawing.Color]::FromArgb(236,238,243); Dim=[Drawing.Color]::FromArgb(135,142,156); Acc=[Drawing.Color]::FromArgb(232,82,58); Ok=[Drawing.Color]::FromArgb(96,200,130) }
$F  = @{ N=New-Object Drawing.Font('Segoe UI',9.5); S=New-Object Drawing.Font('Segoe UI',8); B=New-Object Drawing.Font('Segoe UI Semibold',10); H=New-Object Drawing.Font('Segoe UI Semibold',15); T=New-Object Drawing.Font('Segoe UI Black',13) }
function P([int]$x,[int]$y) { New-Object Drawing.Point($x,$y) }
function Z([int]$w,[int]$h) { New-Object Drawing.Size($w,$h) }

$form = New-Object Windows.Forms.Form -Property @{ Text='Fork Vega 8'; ClientSize=(Z 980 680); StartPosition='CenterScreen'; BackColor=$C.Bg; ForeColor=$C.Fg; Font=$F.N; FormBorderStyle='FixedSingle'; MaximizeBox=$false }

# barra lateral
$side = New-Object Windows.Forms.Panel -Property @{ Location=(P 0 0); Size=(Z 200 680); BackColor=$C.Side }
$form.Controls.Add($side)
$side.Controls.Add((New-Object Windows.Forms.Label -Property @{ Text='FORK VEGA 8'; Font=$F.T; ForeColor=$C.Acc; AutoSize=$true; Location=(P 18 18) }))
$side.Controls.Add((New-Object Windows.Forms.Label -Property @{ Text='Ryzen 7 5825U  |  Vega 8'; Font=$F.S; ForeColor=$C.Dim; AutoSize=$true; Location=(P 20 46) }))

# area de conteudo
$head = New-Object Windows.Forms.Label -Property @{ Text=''; Font=$F.H; AutoSize=$true; Location=(P 222 16) }
$headNote = New-Object Windows.Forms.Label -Property @{ Text=''; Font=$F.S; ForeColor=$C.Dim; AutoSize=$false; Size=(Z 740 34); Location=(P 224 46) }
$form.Controls.AddRange(@($head,$headNote))
$host_ = New-Object Windows.Forms.Panel -Property @{ Location=(P 214 84); Size=(Z 756 520); BackColor=$C.Bg }
$form.Controls.Add($host_)

$pages = [ordered]@{}; $pageNotes = @{}; $navBtns = @{}
function New-Page($name, $note) {
  $p = New-Object Windows.Forms.FlowLayoutPanel -Property @{ Dock='Fill'; FlowDirection='TopDown'; WrapContents=$false; AutoScroll=$true; Visible=$false; BackColor=$C.Bg; Padding=(New-Object Windows.Forms.Padding(6,0,0,0)) }
  $host_.Controls.Add($p); $pages[$name] = $p; $pageNotes[$name] = $note
  $b = New-Object Windows.Forms.Button -Property @{ Text=('   ' + $name); TextAlign='MiddleLeft'; FlatStyle='Flat'; Size=(Z 184 36); Location=(P 8 (80 + 40 * ($pages.Count - 1))); BackColor=$C.Side; ForeColor=$C.Fg; Font=$F.B; Cursor='Hand' }
  $b.FlatAppearance.BorderSize = 0; $b.FlatAppearance.MouseOverBackColor = $C.CardHi
  $n = $name; $b.Add_Click({ Show-Page $n }.GetNewClosure())
  $side.Controls.Add($b); $navBtns[$name] = $b
  return $p
}
function Show-Page($name) {
  foreach ($k in $pages.Keys) { $pages[$k].Visible = ($k -eq $name); $navBtns[$k].BackColor = if ($k -eq $name) { $C.Card } else { $C.Side }; $navBtns[$k].ForeColor = if ($k -eq $name) { $C.Acc } else { $C.Fg } }
  $head.Text = $name; $headNote.Text = $pageNotes[$name]
}

function New-Row($panel, $label, $note, [int]$textW = 390) {
  $row = New-Object Windows.Forms.Panel -Property @{ Size=(Z 720 58); BackColor=$C.Card; Margin=(New-Object Windows.Forms.Padding(0,0,0,6)) }
  $row.Controls.Add((New-Object Windows.Forms.Label -Property @{ Text=$label; Font=$F.B; AutoSize=$false; AutoEllipsis=$true; Size=(Z $textW 22); Location=(P 14 6) }))
  $row.Controls.Add((New-Object Windows.Forms.Label -Property @{ Text=$note; Font=$F.S; ForeColor=$C.Dim; AutoSize=$false; AutoEllipsis=$true; Size=(Z $textW 26); Location=(P 14 28) }))
  $panel.Controls.Add($row); return $row
}
# Linha com setinha: mostra o valor escolhido; a setinha abre a linha para baixo com todos os botoes.
function Add-Seg($panel, $label, $note, [string[]]$names) {
  $row = New-Row $panel $label $note 470
  $val = New-Object Windows.Forms.Label -Property @{ Text=''; Font=$F.B; ForeColor=$C.Acc; AutoSize=$false; TextAlign='MiddleRight'; Size=(Z 170 30); Location=(P 494 14) }
  $arrow = New-Object Windows.Forms.Button -Property @{ Text=[string][char]0x25BC; FlatStyle='Flat'; Size=(Z 34 30); Location=(P 672 14); BackColor=$C.Bg; ForeColor=$C.Fg; Font=$F.S; Cursor='Hand' }
  $arrow.FlatAppearance.BorderColor = $C.CardHi
  $row.Controls.AddRange(@($val,$arrow))
  $st = [pscustomobject]@{ Index = 0; Btns = @(); Names = $names; Value = $val; Row = $row; Arrow = $arrow; Open = $false }
  $w = [Math]::Max(60, [Math]::Min(120, [int](692 / $names.Count)))
  for ($i = 0; $i -lt $names.Count; $i++) {
    $b = New-Object Windows.Forms.Button -Property @{ Text=$names[$i]; FlatStyle='Flat'; Size=(Z ($w - 4) 30); Location=(P (14 + $i * $w) 60); BackColor=$C.Bg; ForeColor=$C.Dim; Font=$F.S; Cursor='Hand'; Visible=$false }
    $b.FlatAppearance.BorderColor = $C.CardHi
    $idx = $i; $b.Add_Click({ Set-Seg $st $idx }.GetNewClosure())
    $row.Controls.Add($b); $st.Btns += $b
  }
  $toggle = { Toggle-Seg $st }.GetNewClosure()
  $arrow.Add_Click($toggle); $val.Add_Click($toggle); $val.Cursor = 'Hand'
  return $st
}
function Toggle-Seg($st) {
  $st.Open = -not $st.Open
  $st.Row.Height = if ($st.Open) { 100 } else { 58 }
  $st.Arrow.Text = if ($st.Open) { [string][char]0x25B2 } else { [string][char]0x25BC }
  foreach ($b in $st.Btns) { $b.Visible = $st.Open }
}
function Set-Seg($st, [int]$i) {
  $st.Index = [Math]::Max(0, [Math]::Min($i, $st.Btns.Count - 1))
  for ($k = 0; $k -lt $st.Btns.Count; $k++) { $on = $k -eq $st.Index; $st.Btns[$k].BackColor = if ($on) { $C.Acc } else { $C.Bg }; $st.Btns[$k].ForeColor = if ($on) { [Drawing.Color]::White } else { $C.Dim } }
  $st.Value.Text = $st.Names[$st.Index]
}
# Barra deslizante: posicao 0 = padrao, 1..n = passos
function Add-Slider($panel, $label, $note, $steps, $def) {
  $row = New-Row $panel $label $note
  $val = New-Object Windows.Forms.Label -Property @{ Text=''; Font=$F.B; ForeColor=$C.Acc; AutoSize=$false; TextAlign='MiddleRight'; Size=(Z 110 22); Location=(P 596 4) }
  $tb = New-Object Windows.Forms.TrackBar -Property @{ Minimum=0; Maximum=$steps.Count; TickStyle='None'; Size=(Z 290 30); Location=(P 416 24); BackColor=$C.Card; AutoSize=$false }
  $st = [pscustomobject]@{ Bar=$tb; Steps=$steps; Def=$def; Label=$val }
  $upd = { if ($st.Bar.Value -eq 0) { $st.Label.Text = "padrao ($($st.Def))"; $st.Label.ForeColor = $C.Dim } else { $st.Label.Text = $st.Steps[$st.Bar.Value - 1].ToString($inv); $st.Label.ForeColor = $C.Acc } }.GetNewClosure()
  $tb.Add_ValueChanged($upd)
  $row.Controls.AddRange(@($val,$tb)); & $upd
  return $st
}

# ---------- paginas ----------
$pPerf = New-Page 'Perfis' 'Escolha um ponto de partida e ajuste o resto nas outras abas. No Vega 8 o limite e a CPU: baixar graficos muda pouco o FPS (ver aba Diagnostico).'
$pTela = New-Page 'Tela' 'Resolucao, escala e painel. Valem na proxima vez que o jogo abrir.'
$pEf   = New-Page 'Efeitos' 'Cada efeito pode rodar sempre, a cada 2 ou 4 frames, ou ficar desligado. Aplicado pelo menu Numpad 0.'
$opage = @{}
foreach ($v in $Vals) { if (-not $opage[$v.Page]) { $opage[$v.Page] = $null } }
$pDist = New-Page 'Distancia' 'Ate onde o jogo desenha objetos, carros e arvores.'
$pMun  = New-Page 'Mundo' 'Multiplicadores de distancia por tipo de objeto (x1 = do jogo).'
$pImg  = New-Page 'Imagem' 'Luz, texturas, nitidez e limite de FPS. Mudam ao vivo pelo menu Numpad 0.'
$pJogo = New-Page 'Jogo' 'Som, trainer, mouse e comportamento do jogo.'
$pDes  = New-Page 'Desempenho' 'Threads da CPU, memoria e prioridade. Mude um de cada vez e compare o FPS.'
$pBoost= New-Page 'Boost' 'Otimizacoes da runtime. Desligue uma se a imagem quebrar.'
$pAv   = New-Page 'Avancado' 'Variaveis extras da runtime (NOME=valor, uma por linha). Vencem tudo.'
$pageOf = @{ 'Distancia'=$pDist; 'Mundo'=$pMun; 'Imagem'=$pImg; 'Jogo'=$pJogo; 'Boost'=$pBoost; 'Tela'=$pTela; 'Desempenho'=$pDes }

# Perfis
$presetRow = New-Row $pPerf 'Perfis prontos' 'Muda os controles de todas as abas (nao salva sozinho)'
$px = 300
foreach ($name in $Presets.Keys) {
  $b = New-Object Windows.Forms.Button -Property @{ Text=$name; FlatStyle='Flat'; Size=(Z 132 30); Location=(P $px 12); BackColor=$C.Bg; ForeColor=$C.Fg; Font=$F.S; Cursor='Hand' }
  $b.FlatAppearance.BorderColor = $C.Acc; $n = $name; $b.Add_Click({ Apply-Preset $n }.GetNewClosure()); $presetRow.Controls.Add($b); $px += 136
}
$myRow = New-Row $pPerf 'Meus perfis' 'Salve as escolhas atuais com um nome e carregue depois'
$cbProf = New-Object Windows.Forms.ComboBox -Property @{ Size=(Z 170 24); Location=(P 300 15); BackColor=$C.Bg; ForeColor=$C.Fg; FlatStyle='Flat' }
$bLoadP = New-Object Windows.Forms.Button -Property @{ Text='Carregar'; FlatStyle='Flat'; Size=(Z 80 28); Location=(P 476 13); BackColor=$C.Bg; ForeColor=$C.Fg; Font=$F.S }
$bSaveP = New-Object Windows.Forms.Button -Property @{ Text='Salvar perfil'; FlatStyle='Flat'; Size=(Z 100 28); Location=(P 560 13); BackColor=$C.Bg; ForeColor=$C.Fg; Font=$F.S }
$myRow.Controls.AddRange(@($cbProf,$bLoadP,$bSaveP))
$defRow = New-Row $pPerf 'Voltar tudo ao padrao' 'Efeitos e valores no padrao da runtime'
$bDef = New-Object Windows.Forms.Button -Property @{ Text='Restaurar'; FlatStyle='Flat'; Size=(Z 120 30); Location=(P 586 12); BackColor=$C.Bg; ForeColor=$C.Fg; Font=$F.S }
$defRow.Controls.Add($bDef)

# Opcoes de inicio
$optCtl = @{}
foreach ($o in $Opts) {
  $names = if ($o.Names) { $o.Names } else { $o.Vals }
  $s = Add-Seg $pageOf[$o.Page] $o.Name $o.Note $names
  $cur = [string](Get-P $cfg $o.Key $o.Def); $i = [array]::IndexOf($o.Vals, $cur); if ($i -lt 0) { $i = [array]::IndexOf($o.Vals, $o.Def) }
  Set-Seg $s $i; $optCtl[$o.Key] = $s
}
# Efeitos
$rateCodes = 0,2,4,1
$skipObj = Get-P $menu 'Skip' $null; $rateObj = Get-P $menu 'Rate' $null
$groupCtl = @{}
foreach ($g in $Groups) {
  $s = Add-Seg $pEf $g[1] $g[2] @('Ligado','1/2','1/4','Desligado')
  $r = Get-P $rateObj $g[0] $null
  if ($null -eq $r) { $off = Get-P $skipObj $g[0] ($DefaultOff -contains $g[0]); $r = if ($off) { 1 } else { 0 } }
  Set-Seg $s ([array]::IndexOf($rateCodes,[int]$r)); $groupCtl[$g[0]] = $s
}
# Valores do menu
$valObj = Get-P $menu 'Val' $null
$valCtl = @{}
foreach ($v in $Vals) {
  $page = $pageOf[$v.Page]; if (-not $page) { $page = $pJogo }
  $s = Add-Slider $page $v.Name '' $v.Steps $v.Def
  $at = [int](Get-P $valObj $v.Key -1); $s.Bar.Value = [Math]::Max(0, [Math]::Min($at + 1, $v.Steps.Count)); $valCtl[$v.Key] = $s
}
# Avancado
$tx = New-Object Windows.Forms.TextBox -Property @{ Multiline=$true; ScrollBars='Vertical'; Size=(Z 716 300); BackColor=$C.Card; ForeColor=$C.Fg; BorderStyle='FixedSingle'; Font=(New-Object Drawing.Font('Consolas',9.5)); Text=(([string]$cfg.Extra) -replace ';',";`r`n") }
$pAv.Controls.Add($tx)

# Diagnostico (ultima sessao)
$pDiag = New-Page 'Diagnostico' 'Numeros da ultima vez que o jogo rodou (do log). Mostra onde o tempo de cada frame vai.'
$diag = New-Object Windows.Forms.TextBox -Property @{ Multiline=$true; ReadOnly=$true; ScrollBars='Vertical'; Size=(Z 716 440); BackColor=$C.Card; ForeColor=$C.Fg; BorderStyle='None'; Font=(New-Object Drawing.Font('Consolas',10)) }
$bDiag = New-Object Windows.Forms.Button -Property @{ Text='Ler ultimo log'; FlatStyle='Flat'; Size=(Z 140 30); BackColor=$C.Card; ForeColor=$C.Fg }
$pDiag.Controls.AddRange(@($bDiag,$diag))
function Get-EndReason([string]$t) {
  $oom = ([regex]::Matches($t, '0x8007000E')).Count
  if ($t -match '887A0005|DEVICE_REMOVED|device removed') { return 'A GPU caiu (device removed), quase sempre depois de ficar sem memoria de video.' }
  if ($t -match 'host GPU failure') { if ($oom) { return "Falta de memoria de video ($oom erros de memoria insuficiente). Tente valores menores em Desempenho > Copias de buffer, ou Escala 3D menor." } else { return 'Erro da GPU na runtime.' } }
  if ($t -match 'title suspended; ending the title') { return 'O jogo foi fechado normalmente.' }
  if ($oom -gt 50) { return "Provavel falta de memoria ($oom erros de memoria insuficiente)." }
  if ($t -match 'panicked') { return 'A runtime travou (panic).' }
  return 'Fechou sem mensagem de erro no log (pode ter sido fechado pelo Windows ou pelo X da janela).'
}
function Read-Diag($dirPath) {
  if ($dirPath) { $d = Get-Item $dirPath } else { $d = Get-ChildItem (Join-Path $DataDir 'logs') -Directory -Filter 'jogo_*' -ErrorAction SilentlyContinue | sort LastWriteTime | select -Last 1 }
  if (-not $d -or -not (Test-Path "$($d.FullName)\run.log")) { $diag.Text = 'Nenhum log ainda.'; return }
  $fs = [IO.File]::Open("$($d.FullName)\run.log", 'Open', 'Read', 'ReadWrite'); $n = [Math]::Min($fs.Length, 6MB); [void]$fs.Seek(-$n, 'End')
  $buf = New-Object byte[] $n; [void]$fs.Read($buf, 0, $n); $fs.Close(); $t = [Text.Encoding]::UTF8.GetString($buf) -replace "\x1b\[[0-9;]*m",''
  $fpsL = [regex]::Matches($t, 'host: ([0-9.]+) fps, ([0-9.]+) ms/frame \(([0-9.]+) preparing.*?; ([0-9.]+) on the GPU; ([0-9.]+) copying back.*?\), ([0-9]+) draws/frame')
  $sub = [regex]::Matches($t, 'that thread worked ([0-9.]+) ms')
  $idle = [regex]::Matches($t, 'nothing of ours queued ([0-9.]+) ms \(the card about ([0-9.]+)% busy')
  $snap = [regex]::Matches($t, 'MB in [0-9]+ ranges of title buffers. copies \(([0-9.]+) MB snapshotted\)')
  $mem = [regex]::Matches($t, 'proc_priv=([0-9]+)MB ws=[0-9]+MB vram=([0-9]+)/([0-9]+)MB')
  function Med($ms, $g) { $a = @($ms | select -Last 40 | % { [double]::Parse($_.Groups[$g].Value, $inv) } | sort); if ($a.Count) { $a[[int]($a.Count/2)] } else { 0 } }
  $o = New-Object Text.StringBuilder
  [void]$o.AppendLine("Sessao: $($d.Name)")
  $tail = $t.Substring([Math]::Max(0, $t.Length - 400000))
  if (-not (Get-Process victory -ErrorAction SilentlyContinue)) { $script:lastReason = Get-EndReason $tail; [void]$o.AppendLine("Como terminou: $($script:lastReason)") }
  [void]$o.AppendLine('')
  if ($fpsL.Count) {
    $fps = Med $fpsL 1; $ms = Med $fpsL 2
    [void]$o.AppendLine(('FPS (mediana)            {0,8:0.0}' -f $fps)); [void]$o.AppendLine(('Tempo por frame          {0,8:0} ms' -f $ms))
    [void]$o.AppendLine(('  CPU preparando          {0,8:0} ms' -f (Med $fpsL 3))); [void]$o.AppendLine(('  copiando de volta       {0,8:0} ms' -f (Med $fpsL 5)))
    [void]$o.AppendLine(('  esperando a GPU         {0,8:0} ms' -f (Med $fpsL 4))); [void]$o.AppendLine(('Desenhos por frame       {0,8:0}' -f (Med $fpsL 6)))
  }
  if ($sub.Count)  { [void]$o.AppendLine(('Thread que envia (1 so)  {0,8:0} ms por frame' -f (Med $sub 1))) }
  if ($idle.Count) { [void]$o.AppendLine(('GPU ocupada              {0,8:0} %' -f (Med $idle 2))); [void]$o.AppendLine(('GPU parada esperando CPU {0,8:0} ms por frame' -f (Med $idle 1))) }
  if ($snap.Count) { [void]$o.AppendLine(('Memoria comparada na CPU {0,8:0} MB por frame' -f (Med $snap 1))) }
  if ($mem.Count)  { $m = $mem[$mem.Count-1]; [void]$o.AppendLine(('RAM do jogo              {0,8:0.0} GB' -f ([double]$m.Groups[1].Value/1024))); [void]$o.AppendLine(('VRAM usada / limite      {0:0.0} / {1:0.0} GB' -f ([double]$m.Groups[2].Value/1024), ([double]$m.Groups[3].Value/1024))) }
  [void]$o.AppendLine(''); [void]$o.AppendLine('Como ler: se "GPU ocupada" esta abaixo de ~90% e a thread que envia passa de 150 ms,')
  [void]$o.AppendLine('o limite e a CPU (traducao do Xbox para PC). Ai baixar graficos quase nao muda o FPS.')
  $diag.Text = $o.ToString()
}
$bDiag.Add_Click({ Read-Diag })

# ---------- rodape ----------
$foot = New-Object Windows.Forms.Panel -Property @{ Location=(P 200 612); Size=(Z 780 68); BackColor=$C.Side }
$status = New-Object Windows.Forms.Label -Property @{ Text=''; Font=$F.S; ForeColor=$C.Dim; AutoSize=$false; Size=(Z 420 40); Location=(P 20 16) }
$bSave = New-Object Windows.Forms.Button -Property @{ Text='Salvar'; FlatStyle='Flat'; Size=(Z 120 40); Location=(P 470 14); BackColor=$C.Card; ForeColor=$C.Fg; Font=$F.B; Cursor='Hand' }
$bPlay = New-Object Windows.Forms.Button -Property @{ Text='JOGAR'; FlatStyle='Flat'; Size=(Z 170 40); Location=(P 598 14); BackColor=$C.Acc; ForeColor=[Drawing.Color]::White; Font=$F.B; Cursor='Hand' }
$bPlay.FlatAppearance.BorderSize = 0; $bSave.FlatAppearance.BorderColor = $C.CardHi
$foot.Controls.AddRange(@($status,$bSave,$bPlay)); $form.Controls.Add($foot)

# ---------- estado <-> controles ----------
function Get-State {
  $s = @{ Cfg=@{}; Groups=@{}; Vals=@{} }
  foreach ($o in $Opts) { $s.Cfg[$o.Key] = $o.Vals[$optCtl[$o.Key].Index] }
  $s.Cfg['Extra'] = ((($tx.Text -split "[;\r\n]+") | ? { $_.Trim() } | % { $_.Trim() }) -join ';')
  foreach ($g in $Groups) { $s.Groups[$g[0]] = $rateCodes[$groupCtl[$g[0]].Index] }
  foreach ($v in $Vals) { $s.Vals[$v.Key] = $valCtl[$v.Key].Bar.Value - 1 }
  return $s
}
function Set-State($s, [switch]$ValuesAreSteps) {
  foreach ($k in @($s.Cfg.Keys)) {
    if ($k -eq 'Extra') { $tx.Text = ([string]$s.Cfg[$k]) -replace ';',";`r`n"; continue }
    $o = $Opts | ? Key -eq $k; if ($o) { Set-Seg $optCtl[$k] ([array]::IndexOf($o.Vals, [string]$s.Cfg[$k])) }
  }
  foreach ($k in @($s.Groups.Keys)) { if ($groupCtl[$k]) { Set-Seg $groupCtl[$k] ([array]::IndexOf($rateCodes, [int]$s.Groups[$k])) } }
  foreach ($k in @($s.Vals.Keys)) {
    $c = $valCtl[$k]; if (-not $c) { continue }
    if ($ValuesAreSteps) { $i = [array]::IndexOf($c.Steps, [double]$s.Vals[$k]); $c.Bar.Value = if ($i -ge 0) { $i + 1 } else { 0 } }
    else { $c.Bar.Value = [Math]::Max(0, [Math]::Min([int]$s.Vals[$k] + 1, $c.Steps.Count)) }
  }
}
function Apply-Preset($name) {
  $p = $Presets[$name]
  foreach ($g in $Groups) { if (-not $p.Groups.ContainsKey($g[0])) { $p.Groups[$g[0]] = if ($DefaultOff -contains $g[0]) { 1 } else { 0 } } }
  Set-State $p -ValuesAreSteps; $status.Text = "Perfil '$name' carregado (ainda nao salvo)."
}
function Refresh-Profiles { $cbProf.Items.Clear(); if (Test-Path $ProfileDir) { Get-ChildItem $ProfileDir -Filter *.json | % { [void]$cbProf.Items.Add($_.BaseName) } } }
Refresh-Profiles
$bSaveP.Add_Click({
  $n = ($cbProf.Text -replace '[\\/:*?"<>|]','').Trim(); if (-not $n) { $status.Text = 'Digite um nome na caixa antes de salvar o perfil.'; return }
  New-Item -ItemType Directory -Force $ProfileDir | Out-Null; Write-Json (Join-Path $ProfileDir "$n.json") (Get-State); Refresh-Profiles; $cbProf.Text = $n; $status.Text = "Perfil '$n' salvo."
})
$bLoadP.Add_Click({
  $f = Join-Path $ProfileDir "$($cbProf.Text).json"; if (-not (Test-Path $f)) { $status.Text = 'Perfil nao encontrado.'; return }
  $j = Read-Json $f; $s = @{ Cfg=@{}; Groups=@{}; Vals=@{} }
  foreach ($sec in 'Cfg','Groups','Vals') { $j.$sec.PSObject.Properties | % { $s[$sec][$_.Name] = $_.Value } }
  Set-State $s; $status.Text = "Perfil '$($cbProf.Text)' carregado (ainda nao salvo)."
})
$bDef.Add_Click({
  foreach ($g in $Groups) { Set-Seg $groupCtl[$g[0]] $(if ($DefaultOff -contains $g[0]) { 3 } else { 0 }) }
  foreach ($k in $valCtl.Keys) { $valCtl[$k].Bar.Value = 0 }
  $status.Text = 'Efeitos e valores no padrao (ainda nao salvo).'
})

# ---------- salvar ----------
function Save-All {
  if (-not $TestDir -and (Get-Process victory -ErrorAction SilentlyContinue)) {
    [Windows.Forms.MessageBox]::Show('O jogo esta aberto. Feche o jogo antes (ou use o menu Numpad 0 dentro dele).','Fork Vega 8') | Out-Null; return $false
  }
  $st = Get-State
  $bk = Join-Path $BackupRoot (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'); New-Item -ItemType Directory -Force $bk | Out-Null
  foreach ($f in $ConfigFile,$MenuFile,$SkipFile) { if (Test-Path $f) { Copy-Item $f $bk } }
  $script:cfg = [pscustomobject]$st.Cfg
  Write-Json $(if ($TestDir) { Join-Path $TestDir 'config.json' } else { $ConfigFile }) $script:cfg
  foreach ($k in 'Skip','Rate','Val') { if (-not $menu.PSObject.Properties[$k]) { Set-P $menu $k ([pscustomobject]@{}) } }
  foreach ($g in $Groups) { $r = $st.Groups[$g[0]]; Set-P $menu.Rate $g[0] $r; Set-P $menu.Skip $g[0] ($r -ne 0) }
  foreach ($v in $Vals) { Set-P $menu.Val $v.Key $st.Vals[$v.Key] }
  New-Item -ItemType Directory -Force $State | Out-Null
  Write-Json $MenuFile $menu
  $mine = @($Vals | ? Live | % Live)
  $keep = @(); if (Test-Path $SkipFile) { $keep = Get-Content $SkipFile | ? { $_ -match '^@([a-z_]+)=' -and $mine -notcontains $Matches[1] } }
  $t = New-Object Text.StringBuilder; [void]$t.Append("# mod menu`n")
  foreach ($g in $Groups) {
    $r = $st.Groups[$g[0]]; if ($r -eq 0) { continue }
    $f = Join-Path $SkipDir "skip_$($g[0]).txt"
    if (Test-Path $f) { [void]$t.Append($(if ($r -eq 1) { "%0`n" } else { "%$r`n" })).Append([IO.File]::ReadAllText($f)).Append("`n") }
  }
  foreach ($v in $Vals) { $i = $st.Vals[$v.Key]; if ($v.Live -and $i -ge 0) { [void]$t.Append("@$($v.Live)=$($v.Steps[$i].ToString($inv))`n") } }
  foreach ($line in $keep) { [void]$t.Append("$line`n") }
  [IO.File]::WriteAllText($SkipFile, $t.ToString(), (New-Object Text.UTF8Encoding $false))
  $status.Text = "Salvo. Backup em backups\$(Split-Path $bk -Leaf)"
  return $true
}

function Get-LaunchEnv {
  $e = [ordered]@{}; foreach ($k in $baseEnv.Keys) { $e[$k] = $baseEnv[$k] }
  $c = $script:cfg
  $e['VICTORY_OUTPUT'] = $c.Output; $e['VICTORY_RENDER_SCALE'] = $c.Scale; $e['VICTORY_ANISO'] = $c.Aniso
  $e['VICTORY_SCRIPTHOOK'] = $c.Trainer; $e['VICTORY_MOUSE_CLIP'] = $c.MouseClip
  if ($c.Audio -eq '0') { $e['VICTORY_AUDIO'] = 'off' }
  if ($c.Hud -eq 'off') { $e['VICTORY_PANEL'] = '0' } else { $e['VICTORY_PANEL'] = '1'; if ($c.Hud -eq 'basic') { $e['VICTORY_PANEL_STYLE'] = 'basic' } }
  $e['VICTORY_PROCESS_PRIORITY'] = $c.Priority
  $e['VICTORY_THIN_THREADS'] = $c.Thin; $e['VICTORY_RECORD_THREADS'] = $c.Record; $e['VICTORY_LAND_THREADS'] = $c.Land
  $e['VICTORY_WINDOW_KB'] = $c.Window; $e['VICTORY_CARD_BUFFERS_MB'] = $c.CardBuf
  if ([int]$c.CardBuf -gt 128) { $e['VICTORY_CARD_ROOM_FOR_BUFFERS'] = '1' }
  $p = $e['VICTORY_PATCH'] -split ','
  if ($c.Sun -eq '1') { $p = $p | ? { $SunPatchAddrs -notcontains ($_ -split '=')[0] } }
  $e['VICTORY_PATCH'] = $p -join ','
  $e['VICTORY_WINDOW_TITLE'] = 'Fork Vega 8'; $e['VICTORY_TITLE_SIMPLE'] = '1'
  $e.Remove('VICTORY_RAM_CENSUS')
  foreach ($kv in ($c.Extra -split ';')) { $i = $kv.IndexOf('='); if ($i -gt 0) { $e[$kv.Substring(0,$i).Trim()] = $kv.Substring($i+1).Trim() } }
  return $e
}
function Start-Victory($vArgs, $log) {
  $e = Get-LaunchEnv
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $env:ComSpec
  $psi.Arguments = "/c `"`"$VictoryExe`" $vArgs > `"$log`" 2>&1`""
  $psi.WorkingDirectory = Split-Path $VictoryExe; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  foreach ($k in @($psi.EnvironmentVariables.Keys)) { if ($k -like 'VICTORY_*') { $psi.EnvironmentVariables.Remove($k) } }
  foreach ($k in $e.Keys) { $psi.EnvironmentVariables[$k] = [string]$e[$k] }
  return [Diagnostics.Process]::Start($psi)
}
# Shaders compilados antes de jogar ("warm --used --again --jobs 6").
function Start-Warm {
  $logDir = Join-Path $DataDir ('logs\warm_' + (Get-Date -Format 'HHmmss')); New-Item -ItemType Directory -Force $logDir | Out-Null
  return Start-Victory 'warm --used --again --jobs 6' (Join-Path $logDir 'warm.log')
}
function Start-Game {
  $logDir = Join-Path $DataDir ('logs\jogo_' + (Get-Date -Format 'HHmmss')); New-Item -ItemType Directory -Force $logDir | Out-Null
  $log = Join-Path $logDir 'run.log'
  [void](Start-Victory "run --execute --console series-s `"$GameExe`"" $log)
  if ($script:cfg.Menu -eq '1' -and -not (Get-Process modmenu -ErrorAction SilentlyContinue)) {
    $mm = Join-Path $AppDir 'modmenu\modmenu.exe'; $cache = Join-Path $DataDir 'cache'
    # Start-Process does not wait (the old "& cmd /c start" kept this window waiting until the menu closed).
    $mArgs = "/c start `"`" /D `"$(Split-Path $mm)`" `"$mm`" --groups `"$SkipDir`" --skip `"$SkipFile`" --process victory --log `"$log`" --cache `"$cache`""
    Start-Process -FilePath $env:ComSpec -ArgumentList $mArgs -WindowStyle Hidden
  }
  return $log
}

$bSave.Add_Click({ try { [void](Save-All) } catch { Write-Err "salvar" $_; [Windows.Forms.MessageBox]::Show("Erro ao salvar: $_") } })
$bPlay.Add_Click({
  try {
    if (Get-Process victory -ErrorAction SilentlyContinue) { [Windows.Forms.MessageBox]::Show('O jogo (victory.exe) ja esta aberto. Feche antes de abrir de novo.','Fork Vega 8') | Out-Null; return }
    if (Save-All) {
      $bPlay.Enabled = $false
      if ($script:cfg.Warm -ne '0') {
        $script:warmProc = Start-Warm; $script:warmStart = Get-Date
        $bPlay.Text = 'PREPARANDO...'; $status.Text = 'Preparando shaders antes de abrir o jogo...'
        $warmWatch.Start()
      } else { Open-Game }
    }
  } catch { Write-Err "jogar" $_; $bPlay.Enabled = $true; [Windows.Forms.MessageBox]::Show("Erro ao abrir o jogo: $_ (detalhes em erros.log)") }
})
function Open-Game {
  $script:gameLog = Split-Path (Start-Game); $script:gameStart = Get-Date; $script:gameSeen = $false
  $bPlay.Enabled = $false; $bPlay.Text = 'JOGO ABERTO'; $status.Text = 'Abrindo o jogo...'
  $form.WindowState = 'Minimized'; $watch.Start()
}
$warmWatch = New-Object Windows.Forms.Timer -Property @{ Interval = 1000 }
$warmWatch.Add_Tick({ try {
  $secs = [int]((Get-Date) - $script:warmStart).TotalSeconds
  if (-not $script:warmProc.HasExited -and $secs -lt 900) { $status.Text = "Preparando shaders... ${secs}s (o jogo abre sozinho depois)"; return }
  $warmWatch.Stop()
  if (-not $script:warmProc.HasExited) { try { Get-Process victory -ErrorAction SilentlyContinue | Stop-Process -Force } catch {} }
  Open-Game
} catch { $warmWatch.Stop(); Write-Err "preparar" $_; Open-Game } })

# Vigia o jogo: quando ele fecha (normal ou crash), a janela volta e mostra o motivo.
$watch = New-Object Windows.Forms.Timer -Property @{ Interval = 2000 }
$watch.Add_Tick({ try {
  $g = Get-Process victory -ErrorAction SilentlyContinue
  $mins = ((Get-Date) - $script:gameStart).TotalMinutes
  if ($g) { $script:gameSeen = $true; $status.Text = ('Jogo rodando ha {0:0} min. Esta janela volta sozinha quando ele fechar.' -f $mins); return }
  if (-not $script:gameSeen -and $mins -lt 1.5) { return }
  $watch.Stop(); $bPlay.Enabled = $true; $bPlay.Text = 'JOGAR'
  Get-Process modmenu -ErrorAction SilentlyContinue | Stop-Process -Force
  Read-Diag $script:gameLog; Show-Page 'Diagnostico'
  $status.Text = ('O jogo fechou depois de {0:0.0} min. {1}' -f $mins, $script:lastReason)
  $form.WindowState = 'Normal'; $form.Activate(); [Media.SystemSounds]::Exclamation.Play()
  if ($WatchTest) { "state=$($form.WindowState) status=$($status.Text)" | Out-File (Join-Path $TestDir 'watch.txt') -Encoding utf8; $form.Close() }
  } catch { Write-Err 'vigia' $_ }
})
Show-Page 'Perfis'
if ($WatchTest) { $form.Add_Shown({ $script:gameLog = (Get-ChildItem (Join-Path $DataDir 'logs') -Directory | ? Name -eq 'jogo_180344').FullName; $script:gameStart = Get-Date; $script:gameSeen = $false; $form.WindowState = 'Minimized'; $watch.Start() }) }
elseif ($TestDir) {
  $form.Add_Shown({
    if ($Shot) { Toggle-Seg $optCtl['Thin']; Toggle-Seg $optCtl['Output']; foreach ($pg in @($pages.Keys)) { Show-Page $pg; $form.Refresh(); $bm = New-Object Drawing.Bitmap $form.Width,$form.Height; $form.DrawToBitmap($bm,(New-Object Drawing.Rectangle 0,0,$form.Width,$form.Height)); $bm.Save((Join-Path $TestDir "shot_$pg.png")) } }
    $r = Save-All; (Get-LaunchEnv).GetEnumerator() | % { "$($_.Key)=$($_.Value)" } | Set-Content (Join-Path $TestDir 'env.txt')
    "saved=$r status=$($status.Text)" | Out-File (Join-Path $TestDir 'result.txt') -Encoding utf8; $form.Close() })
} elseif ($Play) { $form.Add_Shown({ $bPlay.PerformClick() }) }
[void]$form.ShowDialog()
