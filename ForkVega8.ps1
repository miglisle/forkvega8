# Fork Vega 8 - painel grafico e launcher da runtime VIctory para iGPU AMD Vega.
# Nao mexe em nenhum arquivo do jogo. So edita:
#   ForkVega8\config.json                       (opcoes de inicio; a runtime e iniciada por este app)
#   %LOCALAPPDATA%\victory-rx580\modmenu.json   (efeitos, distancias e luz que o menu Numpad 0 aplica ao abrir o jogo)
#   %LOCALAPPDATA%\victory-rx580\skip.txt       (lista de efeitos que a runtime le ao vivo)
# Antes de salvar faz backup de cada um em ForkVega8\backups\<data>.
param([string]$TestDir = '', [switch]$Play, [switch]$Shot, [switch]$WatchTest, [string]$FakeVictory = '', [switch]$Prep, [string]$ProgressLog = '')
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
  @('fog','Nuvens e neblina','Desligado: céu limpo e grande ganho de FPS.'),
  @('cableshadow','Sombra dos fios de luz','Desligado: um pouco mais rápido.'),
  @('fogvol','Neblina no chão','Desligado: mais rápido, mas pode deixar manchas.'),
  @('cloudbake','Nuvens e luz do céu','Desligado: as nuvens param de se mexer.'),
  @('sptrace','Luz refletida: ray tracing','Desligado: a imagem fica quase igual.'),
  @('sprays','Luz refletida: preparo','Desligado: a imagem fica quase igual.'),
  @('spfilter','Luz refletida: filtro','Desligado: o personagem brilha à noite.'),
  @('spinject','Luz refletida: injeção','Desligado: a lataria dos carros pode sumir.'),
  @('probegather','Luz do mundo: coleta','Ligado: luz mais natural em interiores.'),
  @('probes','Luz do mundo (tudo)','Desligado: sombras chapadas.'),
  @('refl','Reflexos (espelhos e vidros)','Desligado: não ganha FPS e pode borrar.'),
  @('dof','Desfoque, lente e brilho da pele','Desligado: não ganha FPS.'),
  @('water','Simulação da água','Desligado: quebra o cabelo e o mar.'),
  @('shadow','Sombras','Desligado: a imagem fica errada.'),
  @('ao','Oclusão de ambiente (AO)','Escurece suavemente os cantos.'),
  @('farshadow','Sombras distantes','Sombras dos objetos que estão longe.'),
  @('rt','Etapa final do ray tracing','Última etapa da luz com ray tracing.'),
  @('hzbcpu','Imagem de oclusão (CPU)','Teste para objetos que somem.'),
  @('hzb','Mapa de oclusão (tudo)','Desligado: pele escura. Só para teste.'),
  @('cullprev','Recorte do frame anterior','Teste para objetos que somem.'),
  @('killfx','Efeito da tela de morte','Pode travar o jogo. Desligado é mais seguro.'),
  @('bloodcut','Corte de sangue','Pode travar o jogo.'),
  @('blooddecal','Manchas de sangue','Pode travar o jogo.'),
  @('ptfxhit','Partículas de impacto','Pode travar o jogo.')
)
$ShadowGroups = 'shadow','farshadow','cableshadow','ao'
$DefaultOff = 'cableshadow','fogvol','cloudbake','farshadow','rt','killfx'

# Valores do menu: chave, pagina, nome, passos, padrao, nome ao vivo (para skip.txt) ou $null
# Rev: no menu o valor MAIOR e o mais leve; a barra mostra ao contrario para que esquerda = mais leve em todas.
function S { param($k,$p,$n,$steps,$def,$live,[switch]$Rev) [pscustomobject]@{Key=$k;Page=$p;Name=$n;Steps=$steps;Def=$def;Live=$live;Rev=[bool]$Rev} }
$Vals = @(
  (S lod      'Distancia' 'Distância dos detalhes' @(0.05,0.1,0.15,0.25,0.35,0.5,0.75,1,1.5) '1' 'lod_scale'),
  (S small    'Distancia' 'Objetos pequenos ao longe' @(0.5,1,1.5,2,2.5,3.5,5,7) '3.5' 'small_cull' -Rev),
  (S veh      'Distancia' 'Detalhe dos carros ao longe' @(0,0.5,1,1.5,2,3) '1.5' 'veh_cut' -Rev),
  (S treeq    'Distancia' 'Qualidade das árvores' @(0,1,2,3) '0' $null),
  (S impq     'Distancia' 'Árvores distantes' @(0,1,2,3) '0' $null),
  (S w_skyline  'Mundo' 'Silhueta da cidade' @(0,0.01,0.05,0.25,0.5,1,2) 'x1' $null),
  (S w_objects  'Mundo' 'Árvores e objetos' @(0.1,0.25,0.5,0.75,1,1.5,2) 'x1' $null),
  (S w_vehicles 'Mundo' 'Carros' @(0.1,0.25,0.5,0.75,1,1.5,2) 'x1' $null),
  (S w_lights   'Mundo' 'Luzes' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S w_groupb   'Mundo' 'Chão e rua (teste)' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S w_groupd   'Mundo' 'Grupo de detalhes D (teste)' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S w_groupe   'Mundo' 'Grupo de detalhes E (teste)' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S ambient  'Imagem' 'Luz ambiente' @(0.3,0.6,0.8,1,1.3,1.6,2,3) '1' 'ambient'),
  (S texmax   'Imagem' 'Tamanho máximo das texturas' @(1,256,512,1024,2048,4096) '1' 'texmax'),
  (S shade    'Imagem' 'Sombreamento nas dobras' @(0,0.3,0.6,1) '1' 'shade'),
  (S sharpen  'Imagem' 'Nitidez' @(0,0.3,0.6,0.95,1.3) '0' 'sharpen'),
  (S fpscap   'Imagem' 'Limite de FPS' @(0,20,25,30,60,90,144) '0' 'fpscap'),
  (S step     'Jogo' 'Velocidade com FPS baixo (ms)' @(67,100,125,200) '125' $null),
  (S smooth   'Jogo' 'Movimento suave' @(0,1) '1' $null),
  (S max_frame_dt 'Jogo' 'Física dos barcos (ms)' @(0,33,50) '0' 'max_frame_dt'),
  (S nonlasting_wait 'Jogo' 'Objetos faltando × travadas (ms)' @(50,100,250,500,1000,2000,5000) '50' 'nonlasting_wait'),
  (S pipeprep_bg 'Jogo' 'Shaders em segundo plano' @(0,1) '1' 'pipeprep_bg'),
  (S audio    'Jogo' 'Som com o jogo aberto' @(0,1) '1' 'audio'),
  (S fps_wave 'Boost' 'FPS boost' @(1,0) '1' 'fps_wave'),
  (S shader_replace 'Boost' 'Shaders reescritos' @(0,1) '1' 'shader_replace'),
  (S tables_fast 'Boost' 'Tabelas de descritores rápidas' @(0,1) '1' 'tables_fast'),
  (S frame_view_cache 'Boost' 'Cache de views por frame' @(0,1) '1' 'frame_view_cache'),
  (S placed_buf_fast 'Boost' 'Views de buffer rápidas' @(0,1) '1' 'placed_buf_fast'),
  (S view_cache_fine 'Boost' 'Cache de views fino' @(0,1) '1' 'view_cache_fine'),
  (S ambient_fast 'Boost' 'Luz ambiente rápida' @(0,1) '1' 'ambient_fast'),
  (S half_shadow 'Sombras' 'Sombras a meia taxa' @(0,1) '0' 'half_shadow'),
  (S clamp_fits 'Boost' 'Caminho rápido indireto' @(0,1) '1' 'clamp_fits'),
  (S residency_priority 'Boost' 'Prioridade da memória de vídeo' @(0,1) '1' 'residency_priority'),
  (S tex_pace 'Boost' 'Envio de texturas espaçado' @(0,1) '1' 'tex_pace'),
  (S lut_sampler_fix 'Boost' 'Correção de faixas de cor' @(0,1) '1' 'lut_sampler_fix'),
  (S trim_backoff 'Boost' 'Pausa nas limpezas de memória' @(0,1) '1' 'trim_backoff'),
  (S floor_gloss_fix 'Boost' 'Correção de brilho em interiores' @(0,1) '1' 'floor_gloss_fix'),
  (S ambient_safe 'Boost' 'Proteção contra tela preta' @(0,1) '1' 'ambient_safe'),
  (S ui_plane_fallback 'Boost' 'Plano B do menu' @(0,1) '1' 'ui_plane_fallback')
)

# Descricao de cada valor (linha de baixo)
$ValNotes = @{
  lod='Até onde os objetos aparecem com detalhe.'; small='Até onde os objetos pequenos são desenhados.'; veh='Até onde os carros aparecem com detalhe.'
  treeq='0 = baixa, 3 = ultra.'; impq='Qualidade das árvores simplificadas ao longe (0 a 3).'
  w_skyline='Prédios vistos de muito longe.'; w_objects='Distância extra para árvores e objetos.'; w_vehicles='Distância em que os carros aparecem.'
  w_lights='Distância em que as luzes aparecem.'; w_groupb='Distância do chão e da rua.'; w_groupd='Grupo experimental de objetos.'; w_groupe='Grupo experimental de objetos.'
  ambient='Clareia ou escurece as áreas de sombra.'; texmax='1 = sem limite. Menor usa menos memória.'; shade='Escurece dobras e cantos.'
  sharpen='Deixa a imagem mais nítida.'; fpscap='Trava o FPS em um valor. 0 = sem limite.'; step='Quanto o jogo avança por frame quando o FPS cai.'
  smooth='Suaviza o movimento. 1 = ligado.'; max_frame_dt='Evita barcos voando com FPS baixo. 0 = desligado.'; nonlasting_wait='Mais alto: menos objetos faltando, mais travadas.'
  pipeprep_bg='Prepara shaders enquanto você joga.'; audio='Liga ou desliga o som ao vivo. 0 = desligado.'
  fps_wave='Ajuste da runtime para aumentar o FPS.'; shader_replace='Versões mais leves de nuvem, neblina e luz.'
  tables_fast='Acelera o carregamento de descritores.'; frame_view_cache='Guarda views para reduzir cálculos.'
  placed_buf_fast='Melhora o manuseio de buffers.'; view_cache_fine='Usa um cache mais preciso.'
  ambient_fast='Calcula a luz ambiente de forma mais leve.'; half_shadow='Atualiza as sombras com menos frequência. Pode piscar.'
  clamp_fits='Atalho para desenhos indiretos.'; residency_priority='Dá prioridade ao que mais usa a memória de vídeo.'
  tex_pace='Envia texturas aos poucos para travar menos.'; lut_sampler_fix='Remove faixas de cor da imagem.'
  trim_backoff='Espaça as limpezas de memória para travar menos.'; floor_gloss_fix='Remove o brilho estranho do chão em interiores.'
  ambient_safe='Evita tela preta em alguns lugares.'; ui_plane_fallback='Corrige o menu que fica cinza.'
}

# ---------- inicio da runtime ----------
$BaseEnvFile = Join-Path $PSScriptRoot 'base_env.txt'
$ConfigFile  = Join-Path $PSScriptRoot 'config.json'
$ProfileDir  = Join-Path $PSScriptRoot 'perfis'
$VictoryExe  = Join-Path $AppDir 'runtime\victory.exe'
if ($FakeVictory) { $VictoryExe = $FakeVictory }
$ErrLog = Join-Path $PSScriptRoot 'erros.log'
function Write-Err($where, $err) { try { Add-Content $ErrLog ("{0} [{1}] {2}`r`n{3}" -f (Get-Date -Format 'HH:mm:ss'), $where, $err, $err.ScriptStackTrace) } catch {} }
$SunPatchAddrs = '0x5705b63','0x97dc50','0xcc146b','0x1ce8bb7','0x5ad0b19','0x22436f4','0x5ad0a73','0x5ad0a87','0x5ad0a66','0x5ad09fd','0xcc1a8c','0x2243775'

# Opcoes de inicio: chave, pagina, nome, nota, valores, padrao, nomes mostrados
function O { param($k,$p,$n,$note,$vals,$def,$names) [pscustomobject]@{Key=$k;Page=$p;Name=$n;Note=$note;Vals=$vals;Def=$def;Names=$names} }
$Opts = @(
  (O Output 'Tela' 'Resolução da janela' 'O jogo só aceita estes tamanhos.' @('1280x720','1664x936','1920x1080') '1664x936'),
  (O Scale 'Tela' 'Escala 3D' 'Parte da resolução que o jogo desenha. 0.5 = metade.' @('0.5','0.6','0.67','0.75','0.85','1.0') '0.5'),
  (O Aniso 'Tela' 'Filtro anisotrópico' 'Deixa o chão nítido ao longe. Quase não pesa.' @('1','2','4','8','16') '2'),
  (O Sun 'Sombras' 'Sombras do sol' 'Sombras dinâmicas do sol. Pesa e usa mais memória.' @('0','1') '0' @('Desligado','Ligado')),
  (O Hud 'Tela' 'Painel de FPS (F3)' 'Básico: FPS e ms. Completo: inclui draws, GPU e gráfico.' @('basic','full','off') 'basic' @('Básico','Completo','Desligado')),
  (O Audio 'Jogo' 'Som' 'Desligado economiza um pouco de CPU.' @('1','0') '1' @('Ligado','Desligado')),
  (O Trainer 'Jogo' 'Trainer (F4)' 'Abre com a tecla F4 dentro do jogo.' @('1','0') '1' @('Ligado','Desligado')),
  (O MouseClip 'Jogo' 'Prender o mouse na janela' 'Impede o mouse de sair da janela do jogo.' @('0','1') '0' @('Desligado','Ligado')),
  (O Warm 'Jogo' 'Preparar shaders antes de jogar' 'O jogo abre mais devagar, mas trava menos.' @('1','0') '1' @('Ligado','Desligado')),
  (O Menu 'Jogo' 'Abrir o menu Numpad 0 junto' 'Necessário para Efeitos, Distância e Mundo funcionarem.' @('1','0') '1' @('Ligado','Desligado')),
  (O Priority 'Desempenho' 'Prioridade do processo' 'Acima do normal ajuda com outros programas abertos.' @('normal','above') 'normal' @('Normal','Acima do normal')),
  (O Thin 'Desempenho' 'Threads de tradução' 'Traduzem os comandos de desenho. Padrão: 8.' @('4','6','8','10','12','16') '8'),
  (O Record 'Desempenho' 'Threads de gravação' 'Gravam os comandos para a GPU. Padrão: 6.' @('2','4','6','8') '6'),
  (O Land 'Desempenho' 'Threads de cópia' 'Copiam dados para a GPU. Padrão: 3.' @('1','2','3','4','6') '3'),
  (O Window 'Desempenho' 'Janela de memória (KB)' 'Menor duplica menos RAM. Padrão: 64.' @('64','128','256','512') '64'),
  (O VramMB 'Desempenho' 'Limite de memória de vídeo (MB)' 'Experimental. Auto: a runtime decide sozinha.' @('auto','4096','5120','6144') 'auto' @('Auto','4096','5120','6144')),
  (O CardBuf 'Desempenho' 'Cópias de buffer na GPU (MB)' 'Experimental. Maior usa mais memória de vídeo. Padrão: 128.' @('128','256','512') '128'),
  (O Anim 'Avancado' 'Animações da interface' 'Transições e efeitos deste aplicativo.' @('1','0') '1' @('Ligadas','Desligadas'))
)

$Presets = [ordered]@{
  'Vega 8 estável'    = @{ Cfg=@{Scale='0.5';Sun='0';Aniso='4';Priority='above';Thin='8';Record='6';Land='3';Window='64';CardBuf='128'}; Groups=@{fog=0;cableshadow=1;fogvol=1;cloudbake=1;sptrace=0;sprays=0;farshadow=1;rt=1;killfx=1;bloodcut=1;blooddecal=1;ptfxhit=1}; Vals=@{lod=0.25;small=5;veh=3;treeq=0;impq=0;w_skyline=0.5;w_objects=0.5;w_vehicles=0.5;w_lights=0.5} }
  'Desempenho máximo' = @{ Cfg=@{Scale='0.5';Sun='0';Aniso='2'}; Groups=@{fog=1;cableshadow=1;fogvol=1;cloudbake=1;sptrace=1;sprays=1;farshadow=1;rt=1;killfx=1}; Vals=@{lod=0.25;small=5;veh=2;treeq=0;impq=0} }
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

# ---------- componentes (v2.0) ----------
# Todos os controles desenhados aqui: cartao, botao, barra deslizante, lista lateral, status, progresso,
# botoes da barra de titulo e a janela sem borda. FvAnim.Enabled = false desliga todas as animacoes.
$AppVersion = '2.0'
if (-not ('FvForm' -as [type])) {
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Collections.Generic; using System.Diagnostics; using System.Drawing; using System.Drawing.Drawing2D;
using System.Runtime.InteropServices; using System.Windows.Forms;

public static class FvTheme {
  public static Color Bg = Color.FromArgb(16, 17, 21), Side = Color.FromArgb(21, 22, 27), Card = Color.FromArgb(25, 26, 32),
    Line = Color.FromArgb(39, 41, 49), Field = Color.FromArgb(33, 34, 42), FieldHover = Color.FromArgb(43, 45, 54),
    Fg = Color.FromArgb(236, 238, 243), Dim = Color.FromArgb(152, 158, 172), Faint = Color.FromArgb(104, 109, 122),
    Acc = Color.FromArgb(226, 35, 48), AccHover = Color.FromArgb(240, 60, 72), Ok = Color.FromArgb(64, 186, 116), Err = Color.FromArgb(238, 88, 88);
  public static Color Lerp(Color a, Color b, double t) {
    t = Math.Max(0, Math.Min(1, t));
    return Color.FromArgb((int)(a.A + (b.A - a.A) * t), (int)(a.R + (b.R - a.R) * t), (int)(a.G + (b.G - a.G) * t), (int)(a.B + (b.B - a.B) * t));
  }
  public static GraphicsPath Round(RectangleF r, float rad) {
    GraphicsPath g = new GraphicsPath(); rad = Math.Min(rad, Math.Min(r.Width, r.Height) / 2); float d = rad * 2;
    if (rad <= 0.5f) { g.AddRectangle(r); return g; }
    g.AddArc(r.X, r.Y, d, d, 180, 90); g.AddArc(r.Right - d, r.Y, d, d, 270, 90);
    g.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); g.AddArc(r.X, r.Bottom - d, d, d, 90, 90); g.CloseFigure(); return g;
  }
  static Dictionary<float, Font> icons = new Dictionary<float, Font>();
  public static Font Icons(float size) { Font f; if (!icons.TryGetValue(size, out f)) { f = new Font("Segoe MDL2 Assets", size); icons[size] = f; } return f; }
  public const TextFormatFlags Measure = TextFormatFlags.SingleLine | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;
  public const TextFormatFlags Line1 = TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;
}

// Animacao por tempo (padrao ~200 ms, curva suave). Uma animacao por chave; a nova cancela a anterior.
public static class FvAnim {
  public static bool Enabled = true;
  static Dictionary<object, Timer> running = new Dictionary<object, Timer>();
  public static void Run(object key, int ms, Action<double> step, Action done) {
    Stop(key);
    if (!Enabled || ms <= 0) { Safe(step, 1); if (done != null) Safe(done); return; }
    Stopwatch sw = Stopwatch.StartNew(); Timer t = new Timer(); t.Interval = 15;
    t.Tick += delegate {
      double p = Math.Min(1.0, sw.ElapsedMilliseconds / (double)ms);
      Safe(step, 1 - Math.Pow(1 - p, 3));
      if (p >= 1) { t.Stop(); Timer cur; if (running.TryGetValue(key, out cur) && cur == t) running.Remove(key); t.Dispose(); if (done != null) Safe(done); }
    };
    running[key] = t; Safe(step, 0); t.Start();
  }
  public static void Stop(object key) { Timer t; if (running.TryGetValue(key, out t)) { t.Stop(); t.Dispose(); running.Remove(key); } }
  static void Safe(Action<double> a, double v) { try { a(v); } catch { } }
  static void Safe(Action a) { try { a(); } catch { } }
}

public class FvBase : Control {
  public FvBase() { SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true); }
  protected void Begin(Graphics g) { g.Clear(Parent != null ? Parent.BackColor : BackColor); g.SmoothingMode = SmoothingMode.AntiAlias; }
  protected void Tween(string name, double from, double to, int ms, Action<double> set) {
    FvAnim.Run(Tuple.Create((object)this, name), ms, delegate(double t) { set(from + (to - from) * t); Invalidate(); }, null);
  }
}

// Cartao: fundo arredondado e borda fina. Os controles dentro usam BackColor = Fill.
public class FvCard : Panel {
  Color fill = FvTheme.Card, border = FvTheme.Line, accent = Color.Empty; int radius = 10;
  public Color Fill { get { return fill; } set { fill = value; BackColor = value; Invalidate(); } }
  public Color BorderColor { get { return border; } set { border = value; Invalidate(); } }
  public Color Accent { get { return accent; } set { accent = value; Invalidate(); } }
  public int Radius { get { return radius; } set { radius = value; Invalidate(); } }
  public FvCard() { BackColor = fill; SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true); }
  protected override void OnPaintBackground(PaintEventArgs e) {
    Graphics g = e.Graphics; g.Clear(Parent != null ? Parent.BackColor : FvTheme.Bg); g.SmoothingMode = SmoothingMode.AntiAlias;
    RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
    using (GraphicsPath p = FvTheme.Round(r, radius)) { using (SolidBrush b = new SolidBrush(fill)) g.FillPath(b, p); if (border != Color.Empty) using (Pen pen = new Pen(border)) g.DrawPath(pen, p); }
    if (accent != Color.Empty) using (GraphicsPath p = FvTheme.Round(new RectangleF(0, 12, 3, Height - 24), 1.5f)) using (SolidBrush b = new SolidBrush(accent)) g.FillPath(b, p);
  }
}

// Botao. Kind: "secondary" (padrao), "primary" (vermelho), "field" (campo de escolha com seta), "ghost".
public class FvButton : FvBase {
  string kind = "secondary", glyph = ""; bool active, open, pressed; double hoverT, activeT, openT;
  public float GlyphSize = 11; public bool AlignLeft; public Color TextColor = Color.Empty; public int Radius = 8;
  public string Kind { get { return kind; } set { kind = value; Invalidate(); } }
  public string Glyph { get { return glyph; } set { glyph = value ?? ""; Invalidate(); } }
  public bool Active { get { return active; } set { if (active == value) return; active = value; Tween("a", activeT, value ? 1 : 0, 180, delegate(double v) { activeT = v; }); } }
  public bool Open { get { return open; } set { if (open == value) return; open = value; Tween("o", openT, value ? 1 : 0, 200, delegate(double v) { openT = v; }); } }
  public FvButton() { Cursor = Cursors.Hand; SetStyle(ControlStyles.StandardClick | ControlStyles.StandardDoubleClick | ControlStyles.Selectable, false); }
  public void PerformClick() { if (Enabled) OnClick(EventArgs.Empty); }
  protected override void OnTextChanged(EventArgs e) { base.OnTextChanged(e); Invalidate(); }
  protected override void OnEnabledChanged(EventArgs e) { base.OnEnabledChanged(e); Invalidate(); }
  protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); Tween("h", hoverT, 1, 150, delegate(double v) { hoverT = v; }); }
  protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); pressed = false; Tween("h", hoverT, 0, 200, delegate(double v) { hoverT = v; }); }
  protected override void OnMouseDown(MouseEventArgs e) { base.OnMouseDown(e); if (e.Button == MouseButtons.Left) { pressed = true; Invalidate(); } }
  protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); bool was = pressed; pressed = false; Invalidate(); if (was && e.Button == MouseButtons.Left && ClientRectangle.Contains(e.Location) && Enabled) OnClick(EventArgs.Empty); }
  protected override void OnPaint(PaintEventArgs e) {
    Graphics g = e.Graphics; Begin(g);
    Color fill, border, text;
    if (kind == "primary") { fill = FvTheme.Lerp(FvTheme.Acc, FvTheme.AccHover, hoverT); border = Color.Empty; text = Color.White; }
    else if (kind == "ghost") { fill = FvTheme.Lerp(Parent != null ? Parent.BackColor : FvTheme.Card, FvTheme.Field, hoverT); border = Color.Empty; text = FvTheme.Lerp(FvTheme.Dim, FvTheme.Fg, hoverT); }
    else { fill = FvTheme.Lerp(FvTheme.Field, FvTheme.FieldHover, hoverT); border = FvTheme.Line; text = FvTheme.Fg; }
    if (TextColor != Color.Empty) text = TextColor;
    if (activeT > 0) { fill = FvTheme.Lerp(fill, FvTheme.Acc, activeT); border = FvTheme.Lerp(border == Color.Empty ? fill : border, FvTheme.Acc, activeT); text = FvTheme.Lerp(text, Color.White, activeT); }
    if (pressed) fill = FvTheme.Lerp(fill, Color.Black, 0.2);
    if (!Enabled) { fill = FvTheme.Card; border = FvTheme.Line; text = FvTheme.Faint; }
    RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
    using (GraphicsPath p = FvTheme.Round(r, Radius)) { using (SolidBrush b = new SolidBrush(fill)) g.FillPath(b, p); if (border != Color.Empty) using (Pen pen = new Pen(border)) g.DrawPath(pen, p); }
    int pad = 14, chevW = kind == "field" ? 18 : 0, dy = pressed ? 1 : 0;
    Font gf = glyph.Length > 0 ? FvTheme.Icons(GlyphSize) : null;
    Size gs = gf != null ? TextRenderer.MeasureText(g, glyph, gf, new Size(int.MaxValue, int.MaxValue), FvTheme.Measure) : Size.Empty;
    Size ts = TextRenderer.MeasureText(g, Text, Font, new Size(int.MaxValue, int.MaxValue), FvTheme.Measure);
    int gap = gf != null && Text.Length > 0 ? 8 : 0, avail = Width - 2 * pad - chevW - gs.Width - gap;
    int tw = Math.Min(ts.Width, Math.Max(0, avail));
    int x = (AlignLeft || kind == "field") ? pad : (Width - chevW - gs.Width - gap - tw) / 2;
    if (gf != null) TextRenderer.DrawText(g, glyph, gf, new Rectangle(x, dy + 1, gs.Width + 2, Height), text, FvTheme.Line1);
    TextRenderer.DrawText(g, Text, Font, new Rectangle(x + gs.Width + gap, dy, tw + 4, Height), text, FvTheme.Line1);
    if (chevW > 0) {
      float cx = Width - pad - 5, cy = Height / 2f + dy; double a = Math.PI * openT;
      PointF[] pts = new PointF[3]; float[,] src = { { -4.5f, -2f }, { 0, 2.5f }, { 4.5f, -2f } };
      for (int i = 0; i < 3; i++) { double sx = src[i, 0], sy = src[i, 1]; pts[i] = new PointF(cx + (float)(sx * Math.Cos(a) - sy * Math.Sin(a)), cy + (float)(sx * Math.Sin(a) + sy * Math.Cos(a))); }
      using (Pen pen = new Pen(Enabled ? FvTheme.Dim : FvTheme.Faint, 1.6f)) { pen.StartCap = pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round; g.DrawLines(pen, pts); }
    }
  }
}

// Barra deslizante. Value 0..Maximum; o marcador desliza ate o novo valor.
public class FvSlider : FvBase {
  int max = 10, val; double disp, hoverT; bool drag;
  public event EventHandler ValueChanged;
  public int Maximum { get { return max; } set { max = Math.Max(1, value); if (val > max) Value = max; Invalidate(); } }
  public int Value {
    get { return val; }
    set {
      int v = Math.Max(0, Math.Min(max, value)); if (v == val) return; val = v;
      if (drag) { disp = v; Invalidate(); } else Tween("v", disp, v, 180, delegate(double x) { disp = x; });
      if (ValueChanged != null) ValueChanged(this, EventArgs.Empty);
    }
  }
  public FvSlider() { Cursor = Cursors.Hand; TabStop = true; }
  float X0 { get { return 11; } } float W { get { return Width - 22; } }
  protected override void OnPaint(PaintEventArgs e) {
    Graphics g = e.Graphics; Begin(g); float cy = Height / 2f, x = X0 + (float)(W * disp / max);
    using (GraphicsPath p = FvTheme.Round(new RectangleF(X0, cy - 2.5f, W, 5), 2.5f)) using (SolidBrush b = new SolidBrush(FvTheme.Line)) g.FillPath(b, p);
    if (x > X0 + 1) using (GraphicsPath p = FvTheme.Round(new RectangleF(X0, cy - 2.5f, x - X0, 5), 2.5f)) using (SolidBrush b = new SolidBrush(Enabled ? FvTheme.Acc : FvTheme.Faint)) g.FillPath(b, p);
    float halo = (float)(9 + 2 * hoverT);
    using (SolidBrush b = new SolidBrush(Color.FromArgb((int)(40 + 50 * hoverT), FvTheme.Acc))) g.FillEllipse(b, x - halo, cy - halo, halo * 2, halo * 2);
    using (SolidBrush b = new SolidBrush(Color.White)) g.FillEllipse(b, x - 7, cy - 7, 14, 14);
    using (SolidBrush b = new SolidBrush(FvTheme.Acc)) g.FillEllipse(b, x - 4, cy - 4, 8, 8);
  }
  void SetFrom(int mx) { Value = (int)Math.Round((mx - X0) / W * max); }
  protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); Tween("h", hoverT, 1, 150, delegate(double v) { hoverT = v; }); }
  protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); Tween("h", hoverT, 0, 200, delegate(double v) { hoverT = v; }); }
  protected override void OnMouseDown(MouseEventArgs e) { base.OnMouseDown(e); Focus(); if (e.Button == MouseButtons.Left) { SetFrom(e.X); drag = true; } }
  protected override void OnMouseMove(MouseEventArgs e) { base.OnMouseMove(e); if (drag && e.Button == MouseButtons.Left) SetFrom(e.X); }
  protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); drag = false; }
  protected override bool IsInputKey(Keys k) { return k == Keys.Left || k == Keys.Right || base.IsInputKey(k); }
  protected override void OnKeyDown(KeyEventArgs e) { base.OnKeyDown(e); if (e.KeyCode == Keys.Left) Value--; if (e.KeyCode == Keys.Right) Value++; }
}

// Lista da barra lateral com indicador que desliza ate o item escolhido.
public class FvNavList : FvBase {
  List<string> texts = new List<string>(), glyphs = new List<string>(); int sel = -1, hov = -1; double indY = -1;
  public int ItemHeight = 40, Gap = 4, Top0 = 8, PadX = 12;
  public event EventHandler SelectedChanged;
  public void Add(string text, string glyph) { texts.Add(text); glyphs.Add(glyph); Invalidate(); }
  public int Selected { get { return sel; } set { Select(value); } }
  Rectangle Item(int i) { return new Rectangle(PadX, Top0 + i * (ItemHeight + Gap), Width - 2 * PadX, ItemHeight); }
  int HitAt(Point p) { for (int i = 0; i < texts.Count; i++) if (Item(i).Contains(p)) return i; return -1; }
  public void Select(int i) {
    if (i < 0 || i >= texts.Count || i == sel) return; sel = i; double to = Item(i).Y;
    if (indY < 0) { indY = to; Invalidate(); } else Tween("i", indY, to, 220, delegate(double v) { indY = v; });
    if (SelectedChanged != null) SelectedChanged(this, EventArgs.Empty);
  }
  public FvNavList() { TabStop = true; }
  protected override void OnMouseMove(MouseEventArgs e) { base.OnMouseMove(e); int h = HitAt(e.Location); Cursor = h >= 0 ? Cursors.Hand : Cursors.Default; if (h != hov) { hov = h; Invalidate(); } }
  protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); hov = -1; Invalidate(); }
  protected override void OnMouseClick(MouseEventArgs e) { base.OnMouseClick(e); int h = HitAt(e.Location); if (h >= 0) Select(h); }
  protected override bool IsInputKey(Keys k) { return k == Keys.Up || k == Keys.Down || base.IsInputKey(k); }
  protected override void OnKeyDown(KeyEventArgs e) { base.OnKeyDown(e); if (e.KeyCode == Keys.Up) Select(sel - 1); if (e.KeyCode == Keys.Down) Select(sel + 1); }
  protected override void OnPaint(PaintEventArgs e) {
    Graphics g = e.Graphics; Begin(g);
    if (hov >= 0 && hov != sel) using (GraphicsPath p = FvTheme.Round(Item(hov), 8)) using (SolidBrush b = new SolidBrush(Color.FromArgb(12, 255, 255, 255))) g.FillPath(b, p);
    if (sel >= 0) {
      RectangleF r = new RectangleF(PadX, (float)indY, Width - 2 * PadX, ItemHeight);
      using (GraphicsPath p = FvTheme.Round(r, 8)) using (SolidBrush b = new SolidBrush(Color.FromArgb(36, FvTheme.Acc))) g.FillPath(b, p);
      using (GraphicsPath p = FvTheme.Round(new RectangleF(PadX, r.Y + 10, 3, ItemHeight - 20), 1.5f)) using (SolidBrush b = new SolidBrush(FvTheme.Acc)) g.FillPath(b, p);
    }
    Font gf = FvTheme.Icons(12);
    for (int i = 0; i < texts.Count; i++) {
      Rectangle it = Item(i); bool on = i == sel;
      Color c = on ? FvTheme.Fg : (i == hov ? FvTheme.Fg : FvTheme.Dim);
      TextRenderer.DrawText(g, glyphs[i], gf, new Rectangle(it.X + 16, it.Y + 1, 20, it.Height), on ? FvTheme.Acc : c, FvTheme.Line1 | TextFormatFlags.HorizontalCenter);
      TextRenderer.DrawText(g, texts[i], Font, new Rectangle(it.X + 48, it.Y, it.Width - 56, it.Height), c, FvTheme.Line1);
    }
  }
}

// Icone de status: info, ok, error ou busy (circulo girando).
public class FvStatusIcon : FvBase {
  string kind = "info"; float ang; double pop = 1; Timer spin = new Timer();
  public FvStatusIcon() { spin.Interval = 30; spin.Tick += delegate { ang = (ang + 10) % 360; Invalidate(); }; }
  public string Kind {
    get { return kind; }
    set { kind = value; if (kind == "busy" && FvAnim.Enabled) spin.Start(); else spin.Stop(); Tween("p", 0.55, 1, 240, delegate(double v) { pop = v; }); }
  }
  protected override void Dispose(bool d) { if (d) spin.Dispose(); base.Dispose(d); }
  protected override void OnPaint(PaintEventArgs e) {
    Graphics g = e.Graphics; Begin(g); float s = Math.Min(Width, Height) - 4, cx = Width / 2f, cy = Height / 2f;
    if (kind == "busy") {
      RectangleF r = new RectangleF(cx - s / 2 + 1, cy - s / 2 + 1, s - 2, s - 2);
      using (Pen p = new Pen(FvTheme.Line, 2.5f)) g.DrawEllipse(p, r);
      using (Pen p = new Pen(FvTheme.Acc, 2.5f)) { p.StartCap = p.EndCap = LineCap.Round; g.DrawArc(p, r, ang, 100); }
      return;
    }
    Color c = kind == "ok" ? FvTheme.Ok : kind == "error" ? FvTheme.Err : FvTheme.Acc;
    float rr = (float)(s / 2 * pop);
    using (SolidBrush b = new SolidBrush(Color.FromArgb(40, c))) g.FillEllipse(b, cx - rr, cy - rr, rr * 2, rr * 2);
    string gl = kind == "ok" ? "" : kind == "error" ? "" : "";
    TextRenderer.DrawText(g, gl, FvTheme.Icons(kind == "info" ? 10 : 9), new Rectangle(0, 1, Width, Height), c, FvTheme.Line1 | TextFormatFlags.HorizontalCenter);
  }
}

// Barra de progresso vermelha (Style "Marquee" ou "Continuous").
public class FvProgress : FvBase {
  public int Minimum = 0, Maximum = 1000, MarqueeAnimationSpeed = 30; int val; double shown; string style = "Continuous"; float pos; Timer t = new Timer();
  public FvProgress() { t.Interval = 20; t.Tick += delegate { pos = (pos + 0.015f) % 1.4f; Invalidate(); }; }
  public int Value { get { return val; } set { int v = Math.Max(Minimum, Math.Min(Maximum, value)); if (v == val) return; val = v; Tween("v", shown, v, 250, delegate(double x) { shown = x; }); } }
  public string Style { get { return style; } set { style = value; if (style == "Marquee" && FvAnim.Enabled) t.Start(); else t.Stop(); if (style != "Marquee") { shown = val; } Invalidate(); } }
  protected override void Dispose(bool d) { if (d) t.Dispose(); base.Dispose(d); }
  protected override void OnPaint(PaintEventArgs e) {
    Graphics g = e.Graphics; Begin(g); RectangleF r = new RectangleF(0, 0, Width - 1, Height - 1); float rad = Height / 2f;
    using (GraphicsPath p = FvTheme.Round(r, rad)) using (SolidBrush b = new SolidBrush(FvTheme.Line)) g.FillPath(b, p);
    RectangleF f;
    if (style == "Marquee") { float w = Width * 0.3f, x = (pos - 0.3f) * Width; f = RectangleF.Intersect(r, new RectangleF(x, 0, w, Height - 1)); }
    else f = new RectangleF(0, 0, (float)((Width - 1) * (shown - Minimum) / Math.Max(1, Maximum - Minimum)), Height - 1);
    if (f.Width > 1) using (GraphicsPath p = FvTheme.Round(f, Math.Min(rad, f.Width / 2))) using (SolidBrush b = new SolidBrush(FvTheme.Acc)) g.FillPath(b, p);
  }
}

// Botoes minimizar / maximizar / fechar.
public class FvCaptionButton : FvBase {
  string glyph = ""; double h; public bool IsClose;
  public string Glyph { get { return glyph; } set { glyph = value; Invalidate(); } }
  protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); Tween("h", h, 1, 120, delegate(double v) { h = v; }); }
  protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); Tween("h", h, 0, 180, delegate(double v) { h = v; }); }
  protected override void OnPaint(PaintEventArgs e) {
    Graphics g = e.Graphics; Color bg = Parent != null ? Parent.BackColor : FvTheme.Side; g.Clear(bg);
    Color hc = IsClose ? Color.FromArgb(196, 43, 28) : Color.FromArgb(44, 46, 55);
    using (SolidBrush b = new SolidBrush(FvTheme.Lerp(bg, hc, h))) g.FillRectangle(b, ClientRectangle);
    Color fc = IsClose ? FvTheme.Lerp(FvTheme.Dim, Color.White, h) : FvTheme.Lerp(FvTheme.Dim, FvTheme.Fg, h);
    TextRenderer.DrawText(g, glyph, FvTheme.Icons(7.5f), ClientRectangle, fc, FvTheme.Line1 | TextFormatFlags.HorizontalCenter);
  }
}

// Cores do menu suspenso (perfis salvos).
public class FvMenuColors : ProfessionalColorTable {
  public override Color ToolStripDropDownBackground { get { return FvTheme.Field; } }
  public override Color MenuBorder { get { return FvTheme.Line; } }
  public override Color MenuItemBorder { get { return Color.FromArgb(60, FvTheme.Acc); } }
  public override Color MenuItemSelected { get { return Color.FromArgb(60, FvTheme.Acc); } }
  public override Color ImageMarginGradientBegin { get { return FvTheme.Field; } }
  public override Color ImageMarginGradientMiddle { get { return FvTheme.Field; } }
  public override Color ImageMarginGradientEnd { get { return FvTheme.Field; } }
}

// Janela sem borda do Windows: barra de titulo propria, arrastar e redimensionar pela moldura de 6 px.
public class FvForm : Form {
  [DllImport("user32.dll")] static extern bool ReleaseCapture();
  [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
  public int Grip = 6;
  public FvForm() { FormBorderStyle = FormBorderStyle.None; DoubleBuffered = true; SetStyle(ControlStyles.ResizeRedraw, true); Padding = new Padding(Grip); }
  protected override CreateParams CreateParams { get { CreateParams cp = base.CreateParams; cp.Style |= 0x00020000 | 0x00080000; cp.ClassStyle |= 0x00020000; return cp; } }
  protected override void OnResize(EventArgs e) { base.OnResize(e); Padding = WindowState == FormWindowState.Maximized ? new Padding(0) : new Padding(Grip); Invalidate(); }
  protected override void OnPaint(PaintEventArgs e) { base.OnPaint(e); if (WindowState != FormWindowState.Maximized) using (Pen p = new Pen(FvTheme.Line)) e.Graphics.DrawRectangle(p, 0, 0, Width - 1, Height - 1); }
  public void BeginDrag() { if (WindowState != FormWindowState.Normal) return; ReleaseCapture(); SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero); }
  public void ToggleMax() {
    if (WindowState == FormWindowState.Maximized) WindowState = FormWindowState.Normal;
    else { Rectangle wa = Screen.FromHandle(Handle).WorkingArea, sb = Screen.FromHandle(Handle).Bounds; MaximizedBounds = new Rectangle(wa.X - sb.X, wa.Y - sb.Y, wa.Width, wa.Height); WindowState = FormWindowState.Maximized; }
  }
  protected override void WndProc(ref Message m) {
    if (m.Msg == 0x84 && WindowState == FormWindowState.Normal) {   // WM_NCHITTEST: a moldura redimensiona
      long lp = m.LParam.ToInt64(); Point p = PointToClient(new Point((short)(lp & 0xFFFF), (short)((lp >> 16) & 0xFFFF)));
      bool l = p.X < Grip, r = p.X >= Width - Grip, t = p.Y < Grip, b = p.Y >= Height - Grip; int h = 0;
      if (t && l) h = 13; else if (t && r) h = 14; else if (b && l) h = 16; else if (b && r) h = 17; else if (l) h = 10; else if (r) h = 11; else if (t) h = 12; else if (b) h = 15;
      if (h != 0) { m.Result = (IntPtr)h; return; }
    }
    base.WndProc(ref m);
  }
}
'@
}

# ---------- visual ----------
# Grade de 8 px: margem do conteudo 32, cartoes de 72 com 8 entre eles, 24 dentro do cartao.
$Th = @{ Bg=[FvTheme]::Bg; Side=[FvTheme]::Side; Card=[FvTheme]::Card; Line=[FvTheme]::Line; Field=[FvTheme]::Field
        Fg=[FvTheme]::Fg; Dim=[FvTheme]::Dim; Faint=[FvTheme]::Faint; Acc=[FvTheme]::Acc; Ok=[FvTheme]::Ok; Err=[FvTheme]::Err }
function Fnt($name, $size) { New-Object Drawing.Font($name, [single]$size) }
$Fo = @{ Title=(Fnt 'Segoe UI Semibold' 18); Sub=(Fnt 'Segoe UI' 10); RowT=(Fnt 'Segoe UI Semibold' 10.5); RowD=(Fnt 'Segoe UI' 9)
        Btn=(Fnt 'Segoe UI Semibold' 10); Small=(Fnt 'Segoe UI' 9); Nav=(Fnt 'Segoe UI' 10.5); Brand=(Fnt 'Segoe UI Black' 15)
        Play=(Fnt 'Segoe UI Black' 13); Cap=(Fnt 'Segoe UI' 9.5); Mono=(Fnt 'Consolas' 10); StT=(Fnt 'Segoe UI Semibold' 10) }
$Glyph = @{ Perfis=[char]0xE77B; Tela=[char]0xE7F4; Efeitos=[char]0xE790; Sombras=[char]0xE708; Distancia=[char]0xE707; Mundo=[char]0xE909
            Imagem=[char]0xEB9F; Jogo=[char]0xE7FC; Desempenho=[char]0xEC4A; Boost=[char]0xE945; Avancado=[char]0xE90F; Diagnostico=[char]0xE9D9 }
$Me = @{ Pad=32; Row=72; Gap=8; In=24; Text=64 }
$RowW0 = 900   # largura inicial dos cartoes; depois acompanham a janela (Anchor)
function P([int]$x,[int]$y) { New-Object Drawing.Point($x,$y) }
function Z([int]$w,[int]$h) { New-Object Drawing.Size($w,$h) }
function Set-DoubleBuffer($c) { $c.GetType().GetProperty('DoubleBuffered',[Reflection.BindingFlags]'Instance,NonPublic').SetValue($c,$true,$null) }
function New-Lbl($text, $font, $color, $x, $y, $w, $h, $back) {
  $l = New-Object Windows.Forms.Label -Property @{ Text=$text; Font=$font; ForeColor=$color; AutoSize=$false; AutoEllipsis=$true; Location=(P $x $y); Size=(Z $w $h); UseMnemonic=$false }
  if ($back) { $l.BackColor = $back }; return $l
}
function New-Btn($text, $icon, $x, $y, $w, $h, $kind = 'secondary') {
  $b = New-Object FvButton -Property @{ Text=$text; Location=(P $x $y); Size=(Z $w $h); Font=$Fo.Btn }
  $b.Glyph = [string]$icon; $b.Kind = $kind; return $b
}
function Invoke-Anim($key, [int]$ms, [scriptblock]$step, [scriptblock]$done) {
  $d = if ($done) { [Action]$done } else { $null }
  [FvAnim]::Run($key, $ms, [Action[double]]$step, $d)
}
[FvAnim]::Enabled = ([string](Get-P $cfg 'Anim' '1') -ne '0')

# janela
$form = New-Object FvForm -Property @{ Text='Fork Vega 8'; ClientSize=(Z 1200 780); MinimumSize=(Z 1100 720); StartPosition='CenterScreen'; BackColor=$Th.Side; ForeColor=$Th.Fg; Font=$Fo.Sub }
$icoFile = Join-Path $AppDir 'icon.ico'; if (Test-Path $icoFile) { try { $form.Icon = New-Object Drawing.Icon $icoFile } catch {} }

# barra de titulo
$titleBar = New-Object Windows.Forms.Panel -Property @{ Dock='Top'; Height=40; BackColor=$Th.Side }
$titleText = New-Object Windows.Forms.Label -Property @{ Text='Fork Vega 8'; Dock='Fill'; TextAlign='MiddleLeft'; Font=$Fo.Cap; ForeColor=$Th.Dim; Padding=(New-Object Windows.Forms.Padding(16,0,0,0)); UseMnemonic=$false }
$capMin = New-Object FvCaptionButton -Property @{ Dock='Right'; Width=46 }; $capMin.Glyph = [string][char]0xE921
$capMax = New-Object FvCaptionButton -Property @{ Dock='Right'; Width=46 }; $capMax.Glyph = [string][char]0xE922
$capClose = New-Object FvCaptionButton -Property @{ Dock='Right'; Width=46 }; $capClose.Glyph = [string][char]0xE8BB; $capClose.IsClose = $true
$titleBar.Controls.Add($titleText); $titleBar.Controls.Add($capMin); $titleBar.Controls.Add($capMax); $titleBar.Controls.Add($capClose)
$dragTitle = { param($s,$e) if ($e.Button -eq 'Left') { if ($e.Clicks -eq 2) { $form.ToggleMax() } else { $form.BeginDrag() } } }
$titleText.Add_MouseDown($dragTitle); $titleBar.Add_MouseDown($dragTitle)
$capMin.Add_Click({ $form.WindowState = 'Minimized' })
$capMax.Add_Click({ $form.ToggleMax() })
$capClose.Add_Click({ $form.Close() })
$form.Add_Resize({ $capMax.Glyph = [string][char]$(if ($form.WindowState -eq 'Maximized') { 0xE923 } else { 0xE922 }) })

# barra lateral: marca, paginas, versao
$sideP = New-Object Windows.Forms.Panel -Property @{ Dock='Left'; Width=232; BackColor=$Th.Side }
$brand = New-Object Windows.Forms.Panel -Property @{ Dock='Top'; Height=88; BackColor=$Th.Side }
$cpu = try { ((Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0').ProcessorNameString -replace '^AMD |with Radeon Graphics|\s{2,}',' ').Trim() } catch { '' }
$brand.Add_Paint({ param($s,$e)
  $g = $e.Graphics; $g.TextRenderingHint = 'AntiAliasGridFit'
  $fl = [Windows.Forms.TextFormatFlags]'NoPadding,SingleLine'
  $wa = [Windows.Forms.TextRenderer]::MeasureText($g, 'FORK ', $Fo.Brand, [Drawing.Size]::Empty, $fl).Width
  [Windows.Forms.TextRenderer]::DrawText($g, 'FORK ', $Fo.Brand, (P 28 20), $Th.Fg, $fl)
  [Windows.Forms.TextRenderer]::DrawText($g, 'VEGA 8', $Fo.Brand, (P (28 + $wa) 20), $Th.Acc, $fl)
  if ($cpu) { [Windows.Forms.TextRenderer]::DrawText($g, $cpu, $Fo.Small, (P 29 52), $Th.Faint, $fl) } })
$nav = New-Object FvNavList -Property @{ Dock='Fill'; Font=$Fo.Nav; BackColor=$Th.Side }
$sideFoot = New-Object Windows.Forms.Panel -Property @{ Dock='Bottom'; Height=56; BackColor=$Th.Side }
$sideFoot.Controls.Add((New-Object Windows.Forms.Panel -Property @{ Dock='Top'; Height=1; BackColor=$Th.Line }))
$sideFoot.Controls.Add((New-Lbl "Fork Vega 8 v$AppVersion" $Fo.Small $Th.Faint 28 19 110 20))
$gh = New-Btn 'GitHub' $null 136 12 72 32 'ghost'; $gh.Font = $Fo.Small
$gh.Add_Click({ Start-Process 'https://github.com/miglisle/forkvega8' })
$sideFoot.Controls.Add($gh)
$sideP.Controls.Add($nav); $sideP.Controls.Add($sideFoot); $sideP.Controls.Add($brand)
$sideP.Controls.Add((New-Object Windows.Forms.Panel -Property @{ Dock='Right'; Width=1; BackColor=$Th.Line }))

# conteudo: cabecalho, paginas, rodape
$content = New-Object Windows.Forms.Panel -Property @{ Dock='Fill'; BackColor=$Th.Bg }
$header = New-Object Windows.Forms.Panel -Property @{ Dock='Top'; Height=104; BackColor=$Th.Bg }
$head = New-Lbl '' $Fo.Title $Th.Fg 32 24 600 36 $Th.Bg; $head.Anchor = 'Top,Left,Right'
$headNote = New-Lbl '' $Fo.Sub $Th.Dim 33 62 600 22 $Th.Bg; $headNote.Anchor = 'Top,Left,Right'
$header.Controls.AddRange(@($head,$headNote))
$header.Add_Resize({ $head.Width = $header.Width - 64; $headNote.Width = $header.Width - 64 })
$header.Add_Paint({ param($s,$e) $pen = New-Object Drawing.Pen $Th.Line; $e.Graphics.DrawLine($pen, 32, $s.Height - 1, $s.Width - 32, $s.Height - 1); $pen.Dispose() })
$host_ = New-Object Windows.Forms.Panel -Property @{ Dock='Fill'; BackColor=$Th.Bg; Padding=(New-Object Windows.Forms.Padding(32,24,16,0)) }
Set-DoubleBuffer $host_

$pages = [ordered]@{}; $pageNotes = @{}; $pageTitles = @{}; $pageKeys = New-Object Collections.ArrayList
$SbW = [Windows.Forms.SystemInformation]::VerticalScrollBarWidth
function Fit-Page($p) {
  $w = $host_.DisplayRectangle.Width - 16; if ($w -lt 200) { return }
  foreach ($c in $p.Controls) { if ($c.Width -ne $w) { $c.Width = $w } }
}
function Page-Rect { $r = $host_.DisplayRectangle; New-Object Drawing.Rectangle($r.X, $r.Y, ($r.Width + $SbW + 16), $r.Height) }
function Place-Pages { $r = Page-Rect; foreach ($p in $pages.Values) { $p.Bounds = $r; Fit-Page $p } }
$host_.Add_Resize({ Place-Pages })
function New-Page($name, $note, $title) {
  if (-not $title) { $title = $name }
  $p = New-Object Windows.Forms.FlowLayoutPanel -Property @{ FlowDirection='TopDown'; WrapContents=$false; AutoScroll=$true; Visible=$false; BackColor=$Th.Bg; Padding=(New-Object Windows.Forms.Padding(0,0,0,24)) }
  Set-DoubleBuffer $p
  $p.Add_ClientSizeChanged({ param($s,$e) Fit-Page $s })
  $host_.Controls.Add($p); $pages[$name] = $p; $pageNotes[$name] = $note; $pageTitles[$name] = $title; [void]$pageKeys.Add($name)
  $nav.Add($title, [string]$Glyph[$name])
  return $p
}
# Troca de pagina: a nova entra deslizando 24 px e o titulo aparece suave (~200 ms).
function Show-Page($name) {
  $i = $pageKeys.IndexOf($name); if ($nav.Selected -ne $i) { $nav.Selected = $i; return }   # o evento da lista chama Show-Page de novo
  $r = Page-Rect; $new = $pages[$name]
  foreach ($k in $pages.Keys) { if ($k -ne $name) { $pages[$k].Visible = $false } }
  $new.Bounds = $r; $new.Visible = $true; $new.AutoScrollPosition = (P 0 0); Fit-Page $new
  $head.Text = $pageTitles[$name]; $headNote.Text = $pageNotes[$name]
  Invoke-Anim 'page' 200 { param($t)
    $new.Left = $r.X + [int](24 * (1 - $t))
    $head.ForeColor = [FvTheme]::Lerp($Th.Bg, $Th.Fg, $t); $headNote.ForeColor = [FvTheme]::Lerp($Th.Bg, $Th.Dim, $t) }.GetNewClosure() $null
}
$nav.Add_SelectedChanged({ Show-Page $pageKeys[$nav.Selected] })

# Cartao padrao: icone 24 | titulo e descricao a partir de x=64 | controles a direita (largura $ctlW).
function New-Row($panel, $label, $note, [int]$ctlW, $icon = $null) {
  $row = New-Object FvCard -Property @{ Size=(Z $RowW0 $Me.Row); Margin=(New-Object Windows.Forms.Padding(0,0,0,$Me.Gap)) }
  if (-not $icon) { $icon = $Glyph[($pages.Keys | ? { $pages[$_] -eq $panel } | select -First 1)] }
  $tw = $RowW0 - $Me.Text - $Me.In - $ctlW - $Me.In
  $ic = New-Lbl ([string]$icon) ([FvTheme]::Icons(13)) $Th.Acc 20 24 28 24 $row.Fill; $ic.TextAlign = 'MiddleCenter'
  $t = New-Lbl $label $Fo.RowT $Th.Fg $Me.Text 15 $tw 22 $row.Fill; $t.Anchor = 'Top,Left,Right'
  $d = New-Lbl $note $Fo.RowD $Th.Dim $Me.Text 38 $tw 20 $row.Fill; $d.Anchor = 'Top,Left,Right'
  $row.Controls.AddRange(@($ic,$t,$d)); $panel.Controls.Add($row)
  $row | Add-Member -NotePropertyName TitleLbl -NotePropertyValue $t; $row | Add-Member -NotePropertyName NoteLbl -NotePropertyValue $d
  return $row
}
function Right-X([int]$w) { $RowW0 - $Me.In - $w }

# Escolha (campo com seta): abre o cartao para baixo com todas as opcoes.
$SegW = 200
function Add-Seg($panel, $label, $note, [string[]]$names, $key = '') {
  $row = New-Row $panel $label $note $SegW
  $val = New-Btn '' $null (Right-X $SegW) 16 $SegW 40 'field'; $val.Anchor = 'Top,Right'
  $row.Controls.Add($val)
  $st = [pscustomobject]@{ Index = 0; Btns = @(); Names = $names; Value = $val; Row = $row; Open = $false; Key = $key }
  for ($i = 0; $i -lt $names.Count; $i++) {
    $b = New-Btn $names[$i] $null ($Me.Text + $i * 120) 72 112 36; $b.Font = $Fo.Small; $b.Visible = $false
    $idx = $i; $b.Add_Click({ Set-Seg $st $idx; Toggle-Seg $st }.GetNewClosure())
    $row.Controls.Add($b); $st.Btns += $b
  }
  $val.Add_Click({ Toggle-Seg $st }.GetNewClosure())
  return $st
}
function Toggle-Seg($st) {
  $st.Open = -not $st.Open; $st.Value.Open = $st.Open
  $from = $st.Row.Height; $to = if ($st.Open) { $Me.Row + 52 } else { $Me.Row }
  if ($st.Open) { foreach ($b in $st.Btns) { $b.Visible = $true } }
  $row = $st.Row; $open = $st.Open; $btns = $st.Btns
  Invoke-Anim $row 200 { param($t) $row.Height = [int]($from + ($to - $from) * $t) }.GetNewClosure() { if (-not $open) { foreach ($b in $btns) { $b.Visible = $false } } }.GetNewClosure()
}
function Set-Seg($st, [int]$i) {
  $st.Index = [Math]::Max(0, [Math]::Min($i, $st.Btns.Count - 1))
  for ($k = 0; $k -lt $st.Btns.Count; $k++) { $st.Btns[$k].Active = ($k -eq $st.Index) }
  $st.Value.Text = $st.Names[$st.Index]
  if ($st.Key -eq 'Anim') { [FvAnim]::Enabled = ($st.Index -eq 0) }
}
# Barra deslizante: posicao 0 = padrao, 1..n = passos (ao contrario quando Rev)
function Get-SlideIdx($c) { $b = $c.Bar.Value; if ($b -eq 0) { -1 } elseif ($c.Rev) { $c.Steps.Count - $b } else { $b - 1 } }
function Set-SlideIdx($c, [int]$i) { if ($i -lt 0 -or $i -ge $c.Steps.Count) { $c.Bar.Value = 0 } elseif ($c.Rev) { $c.Bar.Value = $c.Steps.Count - $i } else { $c.Bar.Value = $i + 1 } }
$SlW = 224; $PillW = 104
function Add-Slider($panel, $label, $note, $steps, $def, [bool]$rev = $false) {
  $row = New-Row $panel $label $note ($SlW + $Me.Gap + $PillW)
  $tb = New-Object FvSlider -Property @{ Size=(Z $SlW 32); Location=(P (Right-X ($SlW + $Me.Gap + $PillW)) 20); Anchor='Top,Right' }; $tb.Maximum = $steps.Count
  $val = New-Btn '' $null (Right-X $PillW) 18 $PillW 36; $val.Font = $Fo.Small; $val.Anchor = 'Top,Right'
  $st = [pscustomobject]@{ Bar=$tb; Steps=$steps; Def=$def; Label=$val; Rev=$rev }
  $upd = { if ($st.Bar.Value -eq 0) { $st.Label.Text = "Padrão ($($st.Def))"; $st.Label.TextColor = $Th.Dim } else { $i = if ($st.Rev) { $st.Steps.Count - $st.Bar.Value } else { $st.Bar.Value - 1 }; $st.Label.Text = $st.Steps[$i].ToString($inv); $st.Label.TextColor = $Th.Fg }; $st.Label.Invalidate() }.GetNewClosure()
  $tb.Add_ValueChanged($upd)
  $val.Add_Click({ $st.Bar.Value = 0 }.GetNewClosure())   # clicar no valor volta ao padrao
  $row.Controls.AddRange(@($tb,$val)); & $upd
  return $st
}

# ---------- paginas ----------
$pPerf = New-Page 'Perfis' 'Escolha um ponto de partida e ajuste o resto nas outras páginas.' 'Perfil'
$pTela = New-Page 'Tela' 'Resolução, escala e painel. Valem na próxima vez que o jogo abrir.'
$pEf   = New-Page 'Efeitos' 'Cada efeito pode rodar sempre, a cada 2 ou 4 frames, ou ficar desligado.'
$pSom  = New-Page 'Sombras' 'Sombras pesam bastante na Vega 8. Ligue só o que fizer diferença para você.'
$pDist = New-Page 'Distancia' 'Até onde o jogo desenha os detalhes. Esquerda = mais leve, direita = mais bonito.' 'Distância'
$pMun  = New-Page 'Mundo' 'Multiplicadores de distância por tipo de objeto. Esquerda = mais leve.'
$pImg  = New-Page 'Imagem' 'Luz, texturas, nitidez e limite de FPS. Mudam ao vivo pelo menu Numpad 0.'
$pJogo = New-Page 'Jogo' 'Som, trainer, mouse e comportamento do jogo.'
$pDes  = New-Page 'Desempenho' 'Threads, memória e prioridade. Mude uma opção por vez e compare o FPS.'
$pBoost= New-Page 'Boost' 'Otimizações da runtime. Se a imagem quebrar, desligue a última que você mudou.'
$pAv   = New-Page 'Avancado' 'Opções do aplicativo e variáveis extras da runtime.' 'Avançado'
$pageOf = @{ 'Distancia'=$pDist; 'Mundo'=$pMun; 'Imagem'=$pImg; 'Jogo'=$pJogo; 'Boost'=$pBoost; 'Tela'=$pTela; 'Desempenho'=$pDes; 'Sombras'=$pSom; 'Avancado'=$pAv }

# Perfil
$presetRow = New-Row $pPerf 'Perfis prontos' 'Mudam todas as páginas de uma vez. Clique em Salvar para manter.' 0
$presetRow.Height = $Me.Row + 52
$px = $Me.Text
foreach ($name in $Presets.Keys) {
  $b = New-Btn $name $null $px 72 160 36; $b.Font = $Fo.Small
  $n = $name; $b.Add_Click({ Apply-Preset $n }.GetNewClosure()); $presetRow.Controls.Add($b); $px += 168
}
$myW = 208 + 8 + 112 + 8 + 112
$myRow = New-Row $pPerf 'Meus perfis' 'Guarde e carregue suas escolhas.' $myW
$profBox = New-Object FvCard -Property @{ Location=(P (Right-X $myW) 16); Size=(Z 208 40); Anchor='Top,Right' }; $profBox.Fill = $Th.Field; $profBox.Radius = 8
$cbProf = New-Object Windows.Forms.TextBox -Property @{ BorderStyle='None'; BackColor=$Th.Field; ForeColor=$Th.Fg; Font=$Fo.Sub; Location=(P 12 11); Width=184; Anchor='Left,Right,Top' }
$profBox.Controls.Add($cbProf)
$bLoadP = New-Btn 'Carregar' ([char]0xE8E5) (Right-X 232) 16 112 40; $bLoadP.Anchor = 'Top,Right'
$bSaveP = New-Btn 'Salvar' ([char]0xE74E) (Right-X 112) 16 112 40; $bSaveP.Anchor = 'Top,Right'
$myRow.Controls.AddRange(@($profBox,$bLoadP,$bSaveP))
$profMenu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin=$false; Font=$Fo.Sub; BackColor=$Th.Field; ForeColor=$Th.Fg }
$profMenu.Renderer = New-Object Windows.Forms.ToolStripProfessionalRenderer (New-Object FvMenuColors)
$defRow = New-Row $pPerf 'Voltar tudo ao padrão' 'Efeitos e valores voltam ao padrão da runtime.' 160
$bDef = New-Btn 'Restaurar' ([char]0xE777) (Right-X 160) 16 160 40; $bDef.Anchor = 'Top,Right'
$defRow.Controls.Add($bDef)

# Opcoes de inicio
$optCtl = @{}
foreach ($o in $Opts) {
  $names = if ($o.Names) { $o.Names } else { $o.Vals }
  $s = Add-Seg $pageOf[$o.Page] $o.Name $o.Note $names $o.Key
  $cur = [string](Get-P $cfg $o.Key $o.Def); $i = [array]::IndexOf($o.Vals, $cur); if ($i -lt 0) { $i = [array]::IndexOf($o.Vals, $o.Def) }
  Set-Seg $s $i; $optCtl[$o.Key] = $s
}
# Efeitos (as de sombra ficam na pagina Sombras)
$rateCodes = 0,2,4,1
$skipObj = Get-P $menu 'Skip' $null; $rateObj = Get-P $menu 'Rate' $null
$groupCtl = @{}
foreach ($g in $Groups) {
  $gp = if ($ShadowGroups -contains $g[0]) { $pSom } else { $pEf }
  $s = Add-Seg $gp $g[1] $g[2] @('Sempre','A cada 2','A cada 4','Desligado')
  $r = Get-P $rateObj $g[0] $null
  if ($null -eq $r) { $off = Get-P $skipObj $g[0] ($DefaultOff -contains $g[0]); $r = if ($off) { 1 } else { 0 } }
  Set-Seg $s ([array]::IndexOf($rateCodes,[int]$r)); $groupCtl[$g[0]] = $s
}
# Valores do menu
$valObj = Get-P $menu 'Val' $null
$valCtl = @{}
foreach ($v in $Vals) {
  $page = $pageOf[$v.Page]; if (-not $page) { $page = $pJogo }
  $s = Add-Slider $page $v.Name ([string]$ValNotes[$v.Key]) $v.Steps $v.Def $v.Rev
  Set-SlideIdx $s ([int](Get-P $valObj $v.Key -1)); $valCtl[$v.Key] = $s
}
# Avancado: variaveis extras
$avHead = New-Row $pAv 'Variáveis extras' 'Uma por linha, no formato NOME=valor. Têm prioridade sobre tudo.' 0 ([char]0xE943)
$avCard = New-Object FvCard -Property @{ Size=(Z $RowW0 320); Margin=(New-Object Windows.Forms.Padding(0,0,0,$Me.Gap)) }
$tx = New-Object Windows.Forms.TextBox -Property @{ Multiline=$true; ScrollBars='None'; Location=(P 24 16); Size=(Z ($RowW0 - 48) 288); BackColor=$Th.Card; ForeColor=$Th.Fg; BorderStyle='None'; Font=$Fo.Mono; Anchor='Top,Left,Right,Bottom'; Text=(([string]$cfg.Extra) -replace ';',";`r`n") }
$avCard.Controls.Add($tx); $pAv.Controls.Add($avCard)

# Diagnostico (ultima sessao)
$pDiag = New-Page 'Diagnostico' 'Números da última sessão, lidos do log do jogo.' 'Diagnóstico'
$diagRow = New-Row $pDiag 'Última sessão' 'Atualiza os números com o log mais recente.' 168
$bDiag = New-Btn 'Ler último log' ([char]0xE72C) (Right-X 168) 16 168 40; $bDiag.Anchor = 'Top,Right'
$diagRow.Controls.Add($bDiag)
$diagCard = New-Object FvCard -Property @{ Size=(Z $RowW0 440); Margin=(New-Object Windows.Forms.Padding(0,0,0,$Me.Gap)) }
$diag = New-Object Windows.Forms.TextBox -Property @{ Multiline=$true; ReadOnly=$true; ScrollBars='None'; Location=(P 24 16); Size=(Z ($RowW0 - 48) 408); BackColor=$Th.Card; ForeColor=$Th.Fg; BorderStyle='None'; Font=$Fo.Mono; Anchor='Top,Left,Right,Bottom'; Text='Clique em "Ler último log".' }
$diagCard.Controls.Add($diag); $pDiag.Controls.Add($diagCard)
function Get-EndReason([string]$t) {
  $oom = ([regex]::Matches($t, '0x8007000E')).Count
  if ($t -match '887A0005|DEVICE_REMOVED|device removed') { return 'A GPU parou de responder (device removed). Quase sempre acontece depois de faltar memória de vídeo.' }
  if ($t -match 'host GPU failure') { if ($oom) { return "Faltou memória ($oom erros de memória insuficiente). Tente uma Escala 3D menor ou baixe as distâncias." } else { return 'Erro da GPU na runtime.' } }
  if ($t -match 'title suspended; ending the title') { return 'O jogo foi fechado normalmente.' }
  if ($oom -gt 50) { return "Provável falta de memória ($oom erros de memória insuficiente)." }
  if ($t -match 'panicked') { return 'A runtime travou (panic).' }
  return 'Fechou sem mensagem de erro no log (pode ter sido o Windows ou o X da janela).'
}
function Read-Diag($dirPath) {
  if ($dirPath) { $d = Get-Item $dirPath } else { $d = Get-ChildItem (Join-Path $DataDir 'logs') -Directory -Filter 'jogo_*' -ErrorAction SilentlyContinue | sort LastWriteTime | select -Last 1 }
  if (-not $d -or -not (Test-Path "$($d.FullName)\run.log")) { $diag.Text = 'Ainda não há nenhum log. Jogue uma vez e volte aqui.'; return }
  $fs = [IO.File]::Open("$($d.FullName)\run.log", 'Open', 'Read', 'ReadWrite'); $n = [Math]::Min($fs.Length, 6MB); [void]$fs.Seek(-$n, 'End')
  $buf = New-Object byte[] $n; [void]$fs.Read($buf, 0, $n); $fs.Close(); $t = [Text.Encoding]::UTF8.GetString($buf) -replace "\x1b\[[0-9;]*m",''
  $fpsL = [regex]::Matches($t, 'host: ([0-9.]+) fps, ([0-9.]+) ms/frame \(([0-9.]+) preparing.*?; ([0-9.]+) on the GPU; ([0-9.]+) copying back.*?\), ([0-9]+) draws/frame')
  $sub = [regex]::Matches($t, 'that thread worked ([0-9.]+) ms')
  $idle = [regex]::Matches($t, 'nothing of ours queued ([0-9.]+) ms \(the card about ([0-9.]+)% busy')
  $snap = [regex]::Matches($t, 'MB in [0-9]+ ranges of title buffers. copies \(([0-9.]+) MB snapshotted\)')
  $mem = [regex]::Matches($t, 'proc_priv=([0-9]+)MB ws=[0-9]+MB vram=([0-9]+)/([0-9]+)MB')
  function Med($ms, $g) { $a = @($ms | select -Last 40 | % { [double]::Parse($_.Groups[$g].Value, $inv) } | sort); if ($a.Count) { $a[[int]($a.Count/2)] } else { 0 } }
  $o = New-Object Text.StringBuilder
  [void]$o.AppendLine("Sessão: $($d.Name)")
  $tail = $t.Substring([Math]::Max(0, $t.Length - 400000))
  if (-not (Get-Process victory -ErrorAction SilentlyContinue)) { $script:lastReason = Get-EndReason $tail; [void]$o.AppendLine("Como terminou: $($script:lastReason)") }
  [void]$o.AppendLine('')
  if ($fpsL.Count) {
    $fps = Med $fpsL 1; $ms = Med $fpsL 2
    [void]$o.AppendLine(('FPS (mediana)                 {0,8:0.0}' -f $fps)); [void]$o.AppendLine(('Tempo por frame               {0,8:0} ms' -f $ms))
    [void]$o.AppendLine(('  CPU preparando              {0,8:0} ms' -f (Med $fpsL 3))); [void]$o.AppendLine(('  copiando de volta           {0,8:0} ms' -f (Med $fpsL 5)))
    [void]$o.AppendLine(('  esperando a GPU             {0,8:0} ms' -f (Med $fpsL 4))); [void]$o.AppendLine(('Desenhos por frame            {0,8:0}' -f (Med $fpsL 6)))
  }
  if ($sub.Count)  { [void]$o.AppendLine(('Thread de envio (só uma)      {0,8:0} ms por frame' -f (Med $sub 1))) }
  if ($idle.Count) { [void]$o.AppendLine(('GPU ocupada                   {0,8:0} %' -f (Med $idle 2))); [void]$o.AppendLine(('GPU parada esperando a CPU    {0,8:0} ms por frame' -f (Med $idle 1))) }
  if ($snap.Count) { [void]$o.AppendLine(('Memória comparada na CPU      {0,8:0} MB por frame' -f (Med $snap 1))) }
  if ($mem.Count)  { $m = $mem[$mem.Count-1]; [void]$o.AppendLine(('RAM do jogo                   {0,8:0.0} GB' -f ([double]$m.Groups[1].Value/1024))); [void]$o.AppendLine(('Memória de vídeo / limite     {0:0.0} / {1:0.0} GB' -f ([double]$m.Groups[2].Value/1024), ([double]$m.Groups[3].Value/1024))) }
  [void]$o.AppendLine(''); [void]$o.AppendLine('Como ler: se "GPU ocupada" estiver abaixo de ~90% e a thread de envio passar de 150 ms,')
  [void]$o.AppendLine('o limite é a CPU (tradução do Xbox para PC). Nesse caso, baixar os gráficos quase não muda o FPS.')
  $diag.Text = $o.ToString()
}
$bDiag.Add_Click({ Read-Diag; Set-Status 'info' 'Diagnóstico atualizado' 'Números lidos do log mais recente.' })

# ---------- rodape: status | preparar e salvar | jogar ----------
$footP = New-Object Windows.Forms.Panel -Property @{ Dock='Bottom'; Height=96; BackColor=$Th.Bg }
$footP.Add_Paint({ param($s,$e) $pen = New-Object Drawing.Pen $Th.Line; $e.Graphics.DrawLine($pen, 32, 0, $s.Width - 32, 0); $pen.Dispose() })
$footGrid = New-Object Windows.Forms.TableLayoutPanel -Property @{ Dock='Fill'; ColumnCount=3; RowCount=1; BackColor=$Th.Bg; Padding=(New-Object Windows.Forms.Padding(32,20,32,20)) }
[void]$footGrid.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent', 100)))
[void]$footGrid.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('AutoSize')))
[void]$footGrid.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('AutoSize')))
[void]$footGrid.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent', 100)))
$stCard = New-Object FvCard -Property @{ Dock='Fill'; Margin=(New-Object Windows.Forms.Padding(0,0,24,0)) }; $stCard.Accent = $Th.Acc
$stIcon = New-Object FvStatusIcon -Property @{ Location=(P 16 16); Size=(Z 24 24) }
$stTitle = New-Lbl 'Pronto' $Fo.StT $Th.Fg 52 8 300 20 $stCard.Fill; $stTitle.Anchor = 'Top,Left,Right'
$status = New-Lbl 'Ajuste e clique em JOGAR.' $Fo.Small $Th.Dim 52 28 300 20 $stCard.Fill; $status.Anchor = 'Top,Left,Right'
# Barra da preparacao de shaders: rodando (sem numero ainda) e depois a porcentagem real.
$bar = New-Object FvProgress -Property @{ Size=(Z 300 4); Location=(P 52 48); Visible=$false; Anchor='Top,Left,Right' }
$stCard.Controls.AddRange(@($stIcon,$stTitle,$status,$bar))
$stCard.Add_Resize({ $w = $stCard.Width - 68; $stTitle.Width = $w; $status.Width = $w; $bar.Width = $w })
$tips = New-Object Windows.Forms.ToolTip; $status.Add_TextChanged({ $tips.SetToolTip($status, $status.Text) })
$midBox = New-Object Windows.Forms.FlowLayoutPanel -Property @{ AutoSize=$true; WrapContents=$false; BackColor=$Th.Bg; Margin=(New-Object Windows.Forms.Padding(0,0,24,0)) }
$bPrep = New-Btn 'Preparar shaders' ([char]0xE72C) 0 0 176 56; $bPrep.Margin = New-Object Windows.Forms.Padding(0,0,8,0)
$bSave = New-Btn 'Salvar' ([char]0xE74E) 0 0 128 56; $bSave.Margin = New-Object Windows.Forms.Padding(0)
$midBox.Controls.AddRange(@($bPrep,$bSave))
$bPlay = New-Btn 'JOGAR' ([char]0xE768) 0 0 192 56 'primary'; $bPlay.Font = $Fo.Play; $bPlay.GlyphSize = 13; $bPlay.Margin = New-Object Windows.Forms.Padding(0)
$footGrid.Controls.Add($stCard, 0, 0); $footGrid.Controls.Add($midBox, 1, 0); $footGrid.Controls.Add($bPlay, 2, 0)
$footP.Controls.Add($footGrid)
# Status: kind = info | ok | error | busy
function Set-Status($kind, $title, $msg) {
  $stIcon.Kind = $kind; $stTitle.Text = $title; $status.Text = $msg
  $stCard.Accent = switch ($kind) { 'ok' { $Th.Ok } 'error' { $Th.Err } default { $Th.Acc } }
  Invoke-Anim $stTitle 220 { param($t) $stTitle.ForeColor = [FvTheme]::Lerp($Th.Card, $Th.Fg, $t); $status.ForeColor = [FvTheme]::Lerp($Th.Card, $Th.Dim, $t) } $null
}

$content.Controls.Add($host_); $content.Controls.Add($footP); $content.Controls.Add($header)
$form.Controls.Add($content); $form.Controls.Add($sideP); $form.Controls.Add($titleBar)

# ---------- estado <-> controles ----------
function Get-State {
  $s = @{ Cfg=@{}; Groups=@{}; Vals=@{} }
  foreach ($o in $Opts) { $s.Cfg[$o.Key] = $o.Vals[$optCtl[$o.Key].Index] }
  $s.Cfg['Extra'] = ((($tx.Text -split "[;\r\n]+") | ? { $_.Trim() } | % { $_.Trim() }) -join ';')
  foreach ($g in $Groups) { $s.Groups[$g[0]] = $rateCodes[$groupCtl[$g[0]].Index] }
  foreach ($v in $Vals) { $s.Vals[$v.Key] = Get-SlideIdx $valCtl[$v.Key] }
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
    if ($ValuesAreSteps) { Set-SlideIdx $c ([array]::IndexOf($c.Steps, [double]$s.Vals[$k])) }
    else { Set-SlideIdx $c ([int]$s.Vals[$k]) }
  }
}
function Apply-Preset($name) {
  $p = $Presets[$name]
  foreach ($g in $Groups) { if (-not $p.Groups.ContainsKey($g[0])) { $p.Groups[$g[0]] = if ($DefaultOff -contains $g[0]) { 1 } else { 0 } } }
  Set-State $p -ValuesAreSteps; Set-Status 'info' 'Perfil aplicado' "“$name” foi aplicado. Clique em Salvar para manter."
}
function Get-ProfileNames { if (Test-Path $ProfileDir) { @(Get-ChildItem $ProfileDir -Filter *.json | % BaseName) } else { @() } }
function Load-Profile($n) {
  $f = Join-Path $ProfileDir "$n.json"; if (-not (Test-Path $f)) { Set-Status 'error' 'Perfil não encontrado' "Não existe um perfil chamado “$n”."; return }
  $j = Read-Json $f; $s = @{ Cfg=@{}; Groups=@{}; Vals=@{} }
  foreach ($sec in 'Cfg','Groups','Vals') { $j.$sec.PSObject.Properties | % { $s[$sec][$_.Name] = $_.Value } }
  Set-State $s; $cbProf.Text = $n; Set-Status 'info' 'Perfil carregado' "“$n” foi carregado. Clique em Salvar para manter."
}
$bSaveP.Add_Click({
  $n = ($cbProf.Text -replace '[\\/:*?"<>|]','').Trim(); if (-not $n) { Set-Status 'error' 'Falta o nome' 'Digite um nome para o perfil antes de salvar.'; $cbProf.Focus(); return }
  New-Item -ItemType Directory -Force $ProfileDir | Out-Null; Write-Json (Join-Path $ProfileDir "$n.json") (Get-State); $cbProf.Text = $n
  Set-Status 'ok' 'Perfil salvo' "“$n” foi salvo."
})
$bLoadP.Add_Click({
  $profMenu.Items.Clear()
  $names = Get-ProfileNames
  if (-not $names.Count) { Set-Status 'info' 'Nenhum perfil salvo' 'Digite um nome e clique em Salvar para criar o primeiro.'; return }
  foreach ($n in $names) { $it = $profMenu.Items.Add($n); $it.ForeColor = $Th.Fg; $nn = $n; $it.Add_Click({ Load-Profile $nn }.GetNewClosure()) }
  $profMenu.MinimumSize = Z $bLoadP.Width 0
  $profMenu.Show($bLoadP, (P 0 ($bLoadP.Height + 4)))
})
$bDef.Add_Click({
  foreach ($g in $Groups) { Set-Seg $groupCtl[$g[0]] $(if ($DefaultOff -contains $g[0]) { 3 } else { 0 }) }
  foreach ($k in $valCtl.Keys) { $valCtl[$k].Bar.Value = 0 }
  Set-Status 'info' 'Padrão restaurado' 'Efeitos e valores voltaram ao padrão. Clique em Salvar para manter.'
})

# ---------- salvar ----------
function Save-All {
  if (-not $TestDir -and (Get-Process victory -ErrorAction SilentlyContinue)) {
    [Windows.Forms.MessageBox]::Show('O jogo está aberto. Feche o jogo antes de salvar (ou use o menu Numpad 0 dentro dele).','Fork Vega 8') | Out-Null; return $false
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
  Set-Status 'ok' 'Configurações salvas' "Backup em backups\$(Split-Path $bk -Leaf)."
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
  if ($c.VramMB -and $c.VramMB -ne 'auto') { $e['VICTORY_VRAM_BUDGET_MB'] = $c.VramMB }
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
  $script:warmLog = Join-Path $logDir 'warm.log'
  # Cada shader pronto vira uma linha em <cache>\pipelines\warm-done.txt: e dai que sai a porcentagem.
  $script:doneFile = Join-Path $baseEnv['VICTORY_CACHE_DIR'] 'pipelines\warm-done.txt'
  $script:donePos = if (Test-Path $script:doneFile) { (Get-Item $script:doneFile).Length } else { 0 }
  $script:doneCount = 0; $script:toMake = -1
  return Start-Victory 'warm --used --again --jobs 6' $script:warmLog
}
function Read-Shared($path) { try { $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite'); try { (New-Object IO.StreamReader $fs).ReadToEnd() } finally { $fs.Close() } } catch { '' } }
# Novas linhas no warm-done.txt desde o inicio (le so o que foi acrescentado).
function Update-DoneCount {
  if (-not (Test-Path $script:doneFile)) { return }
  try {
    $fs = [IO.File]::Open($script:doneFile, 'Open', 'Read', 'ReadWrite')
    try {
      if ($fs.Length -lt $script:donePos) { $script:donePos = 0 }
      $fs.Position = $script:donePos; $buf = New-Object byte[] 65536
      while (($n = $fs.Read($buf, 0, $buf.Length)) -gt 0) { for ($i = 0; $i -lt $n; $i++) { if ($buf[$i] -eq 10) { $script:doneCount++ } } }
      $script:donePos = $fs.Position
    } finally { $fs.Close() }
  } catch {}
}
function Start-Prep($thenPlay) {
  $script:warmThenPlay = $thenPlay
  $script:warmProc = Start-Warm; $script:warmStart = Get-Date
  $bPlay.Enabled = $false; $bPrep.Enabled = $false; $bSave.Enabled = $false
  $bPrep.Text = 'Preparando...'
  $bar.Value = 0; $bar.Style = 'Marquee'; $bar.Visible = $true
  Set-Status 'busy' 'Preparando shaders' 'Carregando a lista...'
  $warmWatch.Start()
}
function End-Prep {
  $bPrep.Enabled = $true; $bPrep.Text = 'Preparar shaders'; $bSave.Enabled = $true; $bPlay.Enabled = $true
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

$bSave.Add_Click({ try { [void](Save-All) } catch { Write-Err "salvar" $_; Set-Status 'error' 'Erro ao salvar' 'Detalhes em erros.log.' } })
$bPlay.Add_Click({
  try {
    if (Get-Process victory -ErrorAction SilentlyContinue) { [Windows.Forms.MessageBox]::Show('O jogo já está aberto. Feche-o antes de abrir de novo.','Fork Vega 8') | Out-Null; return }
    if (Save-All) {
      if ($script:cfg.Warm -ne '0') { Start-Prep $true } else { Open-Game }
    }
  } catch { Write-Err "jogar" $_; $bPlay.Enabled = $true; Set-Status 'error' 'Erro ao abrir o jogo' 'Detalhes em erros.log.' }
})
$bPrep.Add_Click({
  try {
    if (Get-Process victory -ErrorAction SilentlyContinue) { [Windows.Forms.MessageBox]::Show('O jogo já está aberto. Feche-o antes de preparar os shaders.','Fork Vega 8') | Out-Null; return }
    if (Save-All) { Start-Prep $false }
  } catch { Write-Err "preparar" $_; End-Prep; Set-Status 'error' 'Erro ao preparar shaders' 'Detalhes em erros.log.' }
})
# Transicao ao iniciar: a janela some suavemente e vai para a barra de tarefas.
function Open-Game {
  $bar.Visible = $false; End-Prep
  $script:gameLog = Split-Path (Start-Game); $script:gameStart = Get-Date; $script:gameSeen = $false
  $bPlay.Enabled = $false; $bPlay.Text = 'JOGO ABERTO'; Set-Status 'busy' 'Abrindo o jogo' 'Esta janela volta sozinha quando o jogo fechar.'
  Invoke-Anim 'formfade' 250 { param($t) $form.Opacity = 1 - $t } { $form.WindowState = 'Minimized'; $form.Opacity = 1 }
  $watch.Start()
}
$warmWatch = New-Object Windows.Forms.Timer -Property @{ Interval = 1000 }
$warmWatch.Add_Tick({ try {
  if ($ProgressLog) { try { Add-Content $ProgressLog ("{0:HH:mm:ss} bar={1}/{2} {3} | {4}" -f (Get-Date), $bar.Value, $bar.Style, $bPrep.Text, $status.Text) } catch {} }
  $secs = [int]((Get-Date) - $script:warmStart).TotalSeconds
  $after = if ($script:warmThenPlay) { ' · o jogo abre em seguida' } else { '' }
  if ($script:toMake -lt 0) {
    # "88556 pipelines known, 1481 made before (...), 0 bad; 1482 to make, 6 processes"
    $m = [regex]::Match((Read-Shared $script:warmLog), '; (\d+) to make,')
    if ($m.Success) { $script:toMake = [int]$m.Groups[1].Value; $bar.Style = 'Continuous'; $bar.Value = 0 }
  }
  if (-not $script:warmProc.HasExited -and $secs -lt 900) {
    if ($script:toMake -gt 0) {
      Update-DoneCount
      $done = [Math]::Min($script:doneCount, $script:toMake)
      $bar.Value = [Math]::Min(990, [int](1000 * $done / $script:toMake))
      $status.Text = "$done de $($script:toMake) ($([int](100 * $done / $script:toMake))%) · ${secs}s$after"
    } else { $status.Text = "Carregando a lista... ${secs}s$after" }
    return
  }
  $warmWatch.Stop()
  if (-not $script:warmProc.HasExited) { try { Get-Process victory -ErrorAction SilentlyContinue | Stop-Process -Force } catch {} }
  $bar.Style = 'Continuous'; $bar.Value = 1000
  $made = [regex]::Match((Read-Shared $script:warmLog), '(\d+) made in (\d+) s')
  $msg = if ($made.Success) { "$($made.Groups[1].Value) preparados em $($made.Groups[2].Value)s." } elseif ($script:toMake -eq 0) { 'Nada novo para preparar.' } else { "A preparação terminou em ${secs}s." }
  if ($script:warmThenPlay) { Open-Game } else { End-Prep; $bar.Visible = $false; Set-Status 'ok' 'Shaders prontos' $msg }
} catch { $warmWatch.Stop(); Write-Err "preparar" $_; if ($script:warmThenPlay) { Open-Game } else { End-Prep } } })

# Vigia o jogo: quando ele fecha (normal ou crash), a janela volta e mostra o motivo.
$watch = New-Object Windows.Forms.Timer -Property @{ Interval = 2000 }
$watch.Add_Tick({ try {
  $g = Get-Process victory -ErrorAction SilentlyContinue
  $mins = ((Get-Date) - $script:gameStart).TotalMinutes
  if ($g) { $script:gameSeen = $true; $m = ('Rodando há {0:0} min. Esta janela volta quando o jogo fechar.' -f $mins); if ($stTitle.Text -ne 'Jogo aberto') { Set-Status 'info' 'Jogo aberto' $m } else { $status.Text = $m }; return }
  if (-not $script:gameSeen -and $mins -lt 1.5) { return }
  $watch.Stop(); $bPlay.Enabled = $true; $bPlay.Text = 'JOGAR'
  Get-Process modmenu -ErrorAction SilentlyContinue | Stop-Process -Force
  Read-Diag $script:gameLog; Show-Page 'Diagnostico'
  $kind = if ($script:lastReason -eq 'O jogo foi fechado normalmente.') { 'info' } else { 'error' }
  Set-Status $kind 'O jogo fechou' ('Depois de {0:0.0} min. Veja o motivo em Diagnóstico.' -f $mins)
  $form.Opacity = 0; $form.WindowState = 'Normal'; $form.Activate(); [Media.SystemSounds]::Exclamation.Play()
  Invoke-Anim 'formfade' 220 { param($t) $form.Opacity = $t } $null
  if ($WatchTest) { "state=$($form.WindowState) status=$($stTitle.Text) | $($status.Text)" | Out-File (Join-Path $TestDir 'watch.txt') -Encoding utf8; $form.Close() }
  } catch { Write-Err 'vigia' $_ }
})

# Abertura: a janela aparece suave.
$form.Add_Shown({ Place-Pages; Show-Page 'Perfis'; if (-not $TestDir) { $form.Opacity = 0; Invoke-Anim 'formfade' 220 { param($t) $form.Opacity = $t } $null } })

# ---------- testes (-TestDir) ----------
function Save-Shot($file) { $form.Refresh(); $bm = New-Object Drawing.Bitmap $form.Width,$form.Height; $form.DrawToBitmap($bm,(New-Object Drawing.Rectangle 0,0,$form.Width,$form.Height)); $bm.Save($file); $bm.Dispose() }
function Test-Cuts($tag) {
  # textos que nao cabem no rotulo (cortados com "...")
  $out = @()
  foreach ($k in $pages.Keys) {
    Show-Page $k; [Windows.Forms.Application]::DoEvents()
    $stack = New-Object Collections.Stack; $stack.Push($pages[$k])
    while ($stack.Count) { $c = $stack.Pop(); foreach ($ch in $c.Controls) { $stack.Push($ch) }
      if ($c -is [Windows.Forms.Label] -and $c.Text -and $c.Font.Name -ne 'Segoe MDL2 Assets') {
        $w = [Windows.Forms.TextRenderer]::MeasureText($c.Text, $c.Font).Width - 6
        if ($w -gt $c.Width) { $out += "$tag | $k | $($c.Text) | precisa $w, tem $($c.Width)" } } }
  }
  return $out
}
if ($WatchTest) { $form.Add_Shown({ $script:gameLog = (Get-ChildItem (Join-Path $DataDir 'logs') -Directory | ? Name -eq 'jogo_180344').FullName; $script:gameStart = Get-Date; $script:gameSeen = $false; $form.WindowState = 'Minimized'; $watch.Start() }) }
elseif ($TestDir) {
  $form.Add_Shown({
    if ($Shot) {
      $sw = [Diagnostics.Stopwatch]::StartNew(); while ($sw.ElapsedMilliseconds -lt 500) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 }
      [FvAnim]::Enabled = $false
      Toggle-Seg $optCtl['Thin']; Toggle-Seg $optCtl['Output']
      foreach ($pg in @($pages.Keys)) { Show-Page $pg; Save-Shot (Join-Path $TestDir "shot_$pg.png") }
      $cuts = @(Test-Cuts '1200x780')
      $form.Size = $form.MinimumSize; [Windows.Forms.Application]::DoEvents()
      foreach ($pg in 'Perfis','Tela','Distancia','Boost','Desempenho') { Show-Page $pg; Save-Shot (Join-Path $TestDir "min_$pg.png") }
      $cuts += @(Test-Cuts 'minimo')
      $form.Size = Z 1600 960; [Windows.Forms.Application]::DoEvents()
      foreach ($pg in 'Boost','Perfis') { Show-Page $pg; Save-Shot (Join-Path $TestDir "big_$pg.png") }
      $cuts | Set-Content (Join-Path $TestDir 'cortes.txt') -Encoding utf8
      # controles: barra, escolha e perfil
      $c = $valCtl['lod']; Set-SlideIdx $c 3; $a = "lod idx=$(Get-SlideIdx $c) label=$($c.Label.Text)"
      $c.Label.PerformClick(); $a += " | depois de clicar no valor: idx=$(Get-SlideIdx $c) label=$($c.Label.Text)"
      $s = $optCtl['Scale']; $s.Btns[3].PerformClick(); $a += " | Scale=$($Opts | ? Key -eq 'Scale' | % { $_.Vals[$s.Index] }) campo='$($s.Value.Text)' aberto=$($s.Open)"
      $s.Btns[0].PerformClick()
      $a | Set-Content (Join-Path $TestDir 'controles.txt') -Encoding utf8
      try { $form.Size = Z 1200 780 } catch { "resize: $_`n$($_.ScriptStackTrace)" | Set-Content (Join-Path $TestDir 'erro.txt') }
    }
    try { $r = Save-All } catch { "$_`n$($_.ScriptStackTrace)" | Set-Content (Join-Path $TestDir 'erro.txt'); $form.Close(); return }
    (Get-LaunchEnv).GetEnumerator() | % { "$($_.Key)=$($_.Value)" } | Set-Content (Join-Path $TestDir 'env.txt')
    "saved=$r status=$($stTitle.Text) | $($status.Text)" | Out-File (Join-Path $TestDir 'result.txt') -Encoding utf8; $form.Close() })
} elseif ($Play) { $form.Add_Shown({ $bPlay.PerformClick() }) } elseif ($Prep) { $form.Add_Shown({ $bPrep.PerformClick() }) }
[void]$form.ShowDialog()
