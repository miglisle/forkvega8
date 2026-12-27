param([string]$TestDir = '', [switch]$Play, [switch]$Shot, [switch]$WatchTest, [string]$FakeVictory = '', [switch]$Prep, [string]$ProgressLog = '')
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture

$AppDir  = $PSScriptRoot
$DataDir = Join-Path $env:LOCALAPPDATA 'ForkVega8'
$PathsFile = Join-Path $AppDir 'caminhos.json'
$paths = if (Test-Path $PathsFile) { Get-Content $PathsFile -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null }
$GameExe = if ($paths -and $paths.Jogo) { $paths.Jogo } else { Join-Path (Split-Path $AppDir) 'gta\game_scarlett_master.exe' }
if (-not $TestDir -and -not (Test-Path (Join-Path $AppDir 'runtime\victory.exe'))) {
  [Windows.Forms.MessageBox]::Show("Missing runtime\victory.exe. Extract the entire archive before starting.",'Fork Vega 8') | Out-Null; exit 1
}
if (-not $TestDir -and -not (Test-Path $GameExe)) {
  $d = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Select the game executable (game_scarlett_master.exe)'; Filter = 'Executable|*.exe' }
  if ($d.ShowDialog() -ne 'OK') { exit 1 }; $GameExe = $d.FileName
}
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

$Groups = @(
  @('fog','Clouds and fog','Draws clouds and atmospheric haze.'),
  @('cableshadow','Cable shadows','Shadows cast by power lines.'),
  @('fogvol','Ground fog','Volumetric fog close to the ground.'),
  @('cloudbake','Cloud lighting','Updates clouds and sky lighting.'),
  @('sptrace','Reflections · tracing','Traces reflected light.'),
  @('sprays','Reflections · preparation','Keep enabled to avoid bright highlights.'),
  @('spfilter','Reflections · filter','Disabling this can cause a glow at night.'),
  @('spinject','Reflections · injection','Disabling this can affect vehicle surfaces.'),
  @('probegather','World lighting · gather','Collects lighting samples for interiors.'),
  @('probes','World lighting · probes','Updates indirect lighting in the world.'),
  @('refl','Mirrors and glass','Draws reflections on reflective surfaces.'),
  @('dof','Lens and skin effects','Includes depth of field and skin highlights.'),
  @('water','Water simulation','Updates water movement.'),
  @('shadow','Shadows','Controls shadow rendering.'),
  @('ao','Ambient occlusion','Adds contact shading around nearby surfaces.'),
  @('farshadow','Distant shadows','Draws shadows farther from the camera.'),
  @('rt','Ray tracing · final pass','Combines the final ray tracing results.'),
  @('hzbcpu','CPU occlusion image','Prepares visibility information for the CPU.'),
  @('hzb','Occlusion map','Builds the visibility map.'),
  @('cullprev','Previous frame culling','Uses visibility data from the previous frame.'),
  @('killfx','Death screen','Screen effect when the player dies.'),
  @('bloodcut','Blood cutouts','Controls the blood cutout pass.'),
  @('blooddecal','Blood decals','Draws blood marks on surfaces.'),
  @('ptfxhit','Impact particles','Draws particles at impact points.')
)
$ShadowGroups = 'shadow','farshadow','cableshadow','ao'
$DefaultOff = 'cableshadow','fogvol','cloudbake','farshadow','rt','killfx'

function S { param($k,$p,$n,$steps,$def,$live,[switch]$Rev) [pscustomobject]@{Key=$k;Page=$p;Name=$n;Steps=$steps;Def=$def;Live=$live;Rev=[bool]$Rev} }
$Vals = @(
  (S lod      'Distancia' 'Object detail distance' @(0.05,0.1,0.15,0.25,0.35,0.5,0.75,1,1.5) '1' 'lod_scale'),
  (S small    'Distancia' 'Small objects' @(0.5,1,1.5,2,2.5,3.5,5,7) '3.5' 'small_cull' -Rev),
  (S veh      'Distancia' 'Distant vehicles' @(0,0.5,1,1.5,2,3) '1.5' 'veh_cut' -Rev),
  (S treeq    'Distancia' 'Tree quality' @(0,1,2,3) '0' $null),
  (S impq     'Distancia' 'Distant trees' @(0,1,2,3) '0' $null),
  (S w_skyline  'Mundo' 'City skyline' @(0,0.01,0.05,0.25,0.5,1,2) 'x1' $null),
  (S w_objects  'Mundo' 'Trees and props' @(0.1,0.25,0.5,0.75,1,1.5,2) 'x1' $null),
  (S w_vehicles 'Mundo' 'Vehicles' @(0.1,0.25,0.5,0.75,1,1.5,2) 'x1' $null),
  (S w_lights   'Mundo' 'Light distance' @(0,0.01,0.02,0.03,0.05,0.075,0.1,0.15,0.25,0.35,0.5,0.75,1,1.5,2) 'x1' $null),
  (S w_lightcap 'Mundo' 'Light distance cap' @(0.01,0.02,0.05,0.1,0.25,0.5,1,2) 'off' $null),
  (S w_groupb   'Mundo' 'Road detail' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S w_groupd   'Mundo' 'Detail group D' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S w_groupe   'Mundo' 'Detail group E' @(0,0.1,0.25,0.5,1,1.5,2) 'x1' $null),
  (S ambient  'Imagem' 'Ambient lighting' @(0.3,0.6,0.8,1,1.3,1.6,2,3) '1' 'ambient'),
  (S texmax   'Imagem' 'Texture size limit' @(1,256,512,1024,2048,4096) '1' 'texmax'),
  (S shade    'Imagem' 'Crease shading' @(0,0.3,0.6,1) '1' 'shade'),
  (S sharpen  'Imagem' 'Sharpening' @(0,0.3,0.6,0.95,1.3) '0' 'sharpen'),
  (S fpscap   'Imagem' 'Frame limit' @(0,20,25,30,60,90,144) '0' 'fpscap'),
  (S step     'Jogo' 'Low FPS simulation step' @(67,100,125,200) '125' $null),
  (S smooth   'Jogo' 'Smooth motion' @(0,1) '1' $null),
  (S max_frame_dt 'Jogo' 'Boat physics' @(0,33,50) '0' 'max_frame_dt'),
  (S nonlasting_wait 'Jogo' 'Resource wait time' @(50,100,250,500,1000,2000,5000) '50' 'nonlasting_wait'),
  (S pipeprep_bg 'Jogo' 'Background shaders' @(0,1) '1' 'pipeprep_bg'),
  (S audio    'Jogo' 'Game audio' @(0,1) '1' 'audio'),
  (S fps_wave 'Boost' 'FPS boost' @(1,0) '1' 'fps_wave'),
  (S shader_replace 'Boost' 'Replacement shaders' @(0,1) '1' 'shader_replace'),
  (S tables_fast 'Boost' 'Fast descriptor tables' @(0,1) '1' 'tables_fast'),
  (S frame_view_cache 'Boost' 'Frame view cache' @(0,1) '1' 'frame_view_cache'),
  (S placed_buf_fast 'Boost' 'Fast buffer views' @(0,1) '1' 'placed_buf_fast'),
  (S view_cache_fine 'Boost' 'Fine view cache' @(0,1) '1' 'view_cache_fine'),
  (S ambient_fast 'Boost' 'Fast ambient light' @(0,1) '1' 'ambient_fast'),
  (S half_shadow 'Sombras' 'Half-rate shadows' @(0,1) '0' 'half_shadow'),
  (S clamp_fits 'Boost' 'Fast indirect path' @(0,1) '1' 'clamp_fits'),
  (S residency_priority 'Boost' 'Video memory priority' @(0,1) '1' 'residency_priority'),
  (S tex_pace 'Boost' 'Texture pacing' @(0,1) '1' 'tex_pace'),
  (S lut_sampler_fix 'Boost' 'Color banding fix' @(0,1) '1' 'lut_sampler_fix'),
  (S trim_backoff 'Boost' 'Memory cleanup delay' @(0,1) '1' 'trim_backoff'),
  (S floor_gloss_fix 'Boost' 'Indoor gloss fix' @(0,1) '1' 'floor_gloss_fix'),
  (S ambient_safe 'Boost' 'Dark screen guard' @(0,1) '1' 'ambient_safe'),
  (S ui_plane_fallback 'Boost' 'Menu fallback' @(0,1) '1' 'ui_plane_fallback')
)

$ValNotes = @{
lod='Sets how far detailed objects remain visible.'; small='Higher slider positions retain more small objects.'; veh='Higher slider positions keep vehicle detail longer.'; treeq='From low (0) to ultra (3).'; impq='Quality of simplified trees in the distance.'; w_skyline='Distance scale for the city silhouette.'; w_objects='Distance scale for trees and scenery.'; w_vehicles='Distance scale for vehicles.'; w_lights='Lamp and headlight range. 1 is the original scale.'; w_lightcap='The lower of this cap and Light distance applies.'; w_groupb='Experimental ground and road distance group.'; w_groupd='Experimental distance group. Effects may vary.'; w_groupe='Experimental distance group. Effects may vary.'; ambient='Adjusts ambient light intensity.'; texmax='Maximum texture side length in pixels.'; shade='Controls shading in surface creases.'; sharpen='Adjusts image sharpness.'; fpscap='Target FPS. Zero disables the cap.'; step='Maximum simulation step in milliseconds.'; smooth='Spreads timing changes across frames.'; max_frame_dt='Frame time limit in milliseconds.'; nonlasting_wait='Longer waits may prevent missing objects.'; pipeprep_bg='Prepares pipelines in the background.'; audio='Changes sound while the game is running.'; fps_wave='Enables the runtime performance preset.'; shader_replace='Uses alternative shaders for selected effects.'; tables_fast='Reduces repeated descriptor table work.'; frame_view_cache='Reuses resource views within a frame.'; placed_buf_fast='Uses a faster buffer view path.'; view_cache_fine='Caches individual resource views.'; ambient_fast='Uses an alternative ambient lighting path.'; half_shadow='Updates shadows less often. May flicker.'; clamp_fits='Optimizes indirect commands.'; residency_priority='Adjusts resource residency priority.'; tex_pace='Spreads texture uploads over time.'; lut_sampler_fix='Adjusts color lookup sampling.'; trim_backoff='Limits repeated cleanup attempts.'; floor_gloss_fix='Reduces excessive indoor reflections.'; ambient_safe='Uses the safer ambient lighting path.'; ui_plane_fallback='Uses a fallback for the interface layer.'















}

$BaseEnvFile = Join-Path $PSScriptRoot 'base_env.txt'
$ConfigFile  = Join-Path $PSScriptRoot 'config.json'
$ProfileDir  = Join-Path $PSScriptRoot 'perfis'
$VictoryExe  = Join-Path $AppDir 'runtime\victory.exe'
if ($FakeVictory) { $VictoryExe = $FakeVictory }
$ErrLog = Join-Path $PSScriptRoot 'errors.log'
function Write-Err($where, $err) { try { Add-Content $ErrLog ("{0} [{1}] {2}`r`n{3}" -f (Get-Date -Format 'HH:mm:ss'), $where, $err, $err.ScriptStackTrace) } catch {} }
$SunPatchAddrs = '0x5705b63','0x97dc50','0xcc146b','0x1ce8bb7','0x5ad0b19','0x22436f4','0x5ad0a73','0x5ad0a87','0x5ad0a66','0x5ad09fd','0xcc1a8c','0x2243775'

function O { param($k,$p,$n,$note,$vals,$def,$names) [pscustomobject]@{Key=$k;Page=$p;Name=$n;Note=$note;Vals=$vals;Def=$def;Names=$names} }
$Opts = @(
  (O FvReturn 'Avancado' 'Batch comparison' 'Return compares copies across CPU cores.' @('1','0') '1' @('Enabled','Default')),
  (O FvTaps 'Avancado' 'Short taps' 'Polls every 4 ms and keeps undelivered taps for up to 420 ms.' @('1','0') '1' @('Enabled','Default')),
  (O FvRelay 'Avancado' 'Command relay' 'Relay 2 may cause character distortion.' @('base','1','2') 'base' @('Default','Relay 1','Relay 2')),
  (O DrawPlan 'Avancado' 'Descriptor index' 'Draw reuses descriptor lookups.' @('0','1') '0' @('Default','Enable')),
  (O DrawSigs 'Avancado' 'D3D12 signatures' 'Draw caches indirect command signatures.' @('0','1') '0' @('Default','Enable')),
  (O DrawChunk 'Avancado' 'Translation batch' 'Words per batch. Default is 1024.' @('512','1024','2048') '1024'),
  (O LabWide 'Avancado' 'Parallel comparison' 'Distributes comparisons across threads.' @('base','2','3','4','6','8') 'base' @('Default','2','3','4','6','8')),
  (O LabFV_SIMD 'Avancado' 'AVX2 comparison' 'Compares blocks of 128 bytes.' @('0','1') '0' @('Default','Test')),
  (O LabFV_UNIQUE 'Avancado' 'Duplicate ranges' 'Fallback for exact matches when VICTORY_FV_SHARE_SCANS=0.' @('0','1') '0' @('Default','Test')),
  (O LabFV_POOL 'Avancado' 'Buffer reuse' 'Finds a suitable free buffer by size.' @('0','1') '0' @('Default','Test')),
  (O LabFV_PRESSURE 'Avancado' 'Adaptive memory' 'Experimental memory pressure handling.' @('0','1') '0' @('Default','Test')),
  (O LabVIEW_CACHE_FINE 'Avancado' 'Descriptor cache' 'Controls fine-grained view caching.' @('0','1','off') '0' @('Default','Enable','Disable')),
  (O LabLOCKFREE_POOLS 'Avancado' 'Synchronization' 'Controls lock-free pools.' @('0','1','off') '0' @('Default','Enable','Disable')),
  (O Output 'Tela' 'Output resolution' 'Sets the game window resolution.' @('1280x720','1664x936','1920x1080') '1664x936'),
  (O Scale 'Tela' '3D scale' 'Sets internal rendering scale.' @('0.5','0.6','0.67','0.75','0.85','1.0') '0.5'),
  (O Aniso 'Tela' 'Anisotropic filtering' 'Improves detail at oblique angles.' @('1','2','4','8','16') '2'),
  (O Sun 'Sombras' 'Sun shadows' 'Enables shadows from sunlight.' @('0','1') '0' @('Off','On')),
  (O Zoom 'Tela' 'Start in full screen' 'Sends F11 when the game window opens.' @('0','1') '0' @('Off','On')),
  (O Hud 'Tela' 'FPS panel (F3)' 'Selects the performance overlay.' @('basic','full','off') 'basic' @('Basic','Full','Off')),
  (O Audio 'Jogo' 'Audio' 'Enables game audio at launch.' @('1','0') '1' @('On','Off')),
  (O Trainer 'Jogo' 'Trainer (F7)' 'Loads the offline trainer.' @('1','0') '1' @('On','Off')),
  (O Mnk 'Jogo' 'Keyboard and mouse' 'Disable for controller-only input.' @('1','0') '1' @('On','Off')),
  (O MouseClip 'Jogo' 'Confine cursor' 'Keeps the pointer inside the window.' @('0','1') '0' @('Off','On')),
  (O Warm 'Jogo' 'Prepare shaders' 'Selects which pipelines to prepare before launch.' @('all','used','0') 'all' @('All','Used only','Off')),
  (O Menu 'Jogo' 'In-game menu' 'Starts the Numpad 0 settings menu.' @('1','0') '1' @('On','Off')),
  (O Priority 'Desempenho' 'Process priority' 'Changes the Windows scheduling priority.' @('normal','above') 'normal' @('Normal','Above')),
  (O Thin 'Desempenho' 'Translation threads' 'CPU threads for translation.' @('4','6','8','10','12','16') '8'),
  (O Record 'Desempenho' 'Recording threads' 'Threads for recording graphics commands.' @('2','4','6','8') '6'),
  (O Land 'Desempenho' 'Copy threads' 'Threads for copying data back.' @('1','2','3','4','6') '3'),
  (O Window 'Desempenho' 'Memory window (KB)' 'Window size for memory copies.' @('64','128','256','512') '64'),
  (O VramMB 'Desempenho' 'Video memory budget (MB)' 'Auto lets the runtime choose the budget.' @('auto','4096','5120','6144') 'auto' @('Auto','4096','5120','6144')),
  (O CardBuf 'Desempenho' 'GPU buffer copies (MB)' 'Larger limits can increase memory use.' @('128','256','320','512') '128'),
  (O Anim 'Avancado' 'Interface animations' 'Animates transitions and controls.' @('1','0') '1' @('On','Off')),
  (O Splash 'Avancado' 'Splash screen' 'Shows startup and shader progress.' @('1','0') '1' @('On','Off'))
)

$Presets = [ordered]@{
  'Vega 8 Stable'    = @{ Cfg=@{Scale='0.5';Sun='0';Aniso='4';Priority='above';Thin='8';Record='6';Land='3';Window='64';CardBuf='128'}; Groups=@{fog=0;cableshadow=1;fogvol=1;cloudbake=1;sptrace=0;sprays=0;farshadow=1;rt=1;killfx=1;bloodcut=1;blooddecal=1;ptfxhit=1}; Vals=@{lod=0.25;small=5;veh=3;treeq=0;impq=0;w_skyline=0.5;w_objects=0.5;w_vehicles=0.5;w_lights=0.5} }
  'Performance' = @{ Cfg=@{Scale='0.5';Sun='0';Aniso='2'}; Groups=@{fog=1;cableshadow=1;fogvol=1;cloudbake=1;sptrace=1;sprays=1;farshadow=1;rt=1;killfx=1}; Vals=@{lod=0.25;small=5;veh=2;treeq=0;impq=0} }
  'Balanced'       = @{ Cfg=@{Scale='0.5';Sun='0';Aniso='4'}; Groups=@{fog=0;cableshadow=1;fogvol=1;cloudbake=1;sptrace=1;sprays=1;farshadow=1;rt=1;killfx=1}; Vals=@{lod=1;small=3.5;veh=1.5;treeq=1;impq=1} }
  'Quality'         = @{ Cfg=@{Scale='0.75';Sun='1';Aniso='8'}; Groups=@{fog=0;cableshadow=0;fogvol=0;cloudbake=0;sptrace=0;sprays=0;farshadow=0;rt=1;killfx=1}; Vals=@{lod=1.5;small=1;veh=0.5;treeq=3;impq=3} }
}

function Read-Json($f) { if (Test-Path -LiteralPath $f) { Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null } }
function Write-Json($f, $o) { [IO.File]::WriteAllText($f, ($o | ConvertTo-Json -Depth 30), (New-Object Text.UTF8Encoding $false)) }
function Get-P($o,$k,$d) { if ($o -and $o.PSObject.Properties[$k]) { $o.$k } else { $d } }
function Set-P($o,$k,$v) { if ($o.PSObject.Properties[$k]) { $o.$k = $v } else { $o | Add-Member -NotePropertyName $k -NotePropertyValue $v } }
$menu = Read-Json $MenuFile
if (-not $menu) { $menu = [pscustomobject]@{ Skip=[pscustomobject]@{}; Val=[pscustomobject]@{}; Rate=[pscustomobject]@{}; En=$false; Lang='pt'; Done=@() } }
if (-not (Test-Path $BaseEnvFile)) { [Windows.Forms.MessageBox]::Show("Falta $BaseEnvFile"); exit 1 }
$baseEnv = [ordered]@{}; foreach ($l in Get-Content $BaseEnvFile) { $i = $l.IndexOf('='); if ($i -gt 0) { $baseEnv[$l.Substring(0,$i)] = $l.Substring($i+1).Replace('{LOCALAPPDATA}', $env:LOCALAPPDATA).Replace('{APP}', $AppDir).Replace('{DATA}', $DataDir) } }
$cfg = Read-Json $ConfigFile
if (-not $cfg) { $cfg = [pscustomobject]@{} }
foreach ($k in 'Sun','Audio','Trainer','MouseClip','Menu') { $v = Get-P $cfg $k $null; if ($v -is [bool]) { Set-P $cfg $k ([string][int]$v) } }
if ($null -eq (Get-P $cfg 'Extra' $null)) { Set-P $cfg 'Extra' 'VICTORY_XMEM_COMMIT=1;VICTORY_INPLACE=1;VICTORY_INPLACE_VIEWS=1;VICTORY_INPLACE_SECTIONS_MB=512' }

if (-not ('FvSplash' -as [type])) {
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Text;
using System.Runtime.InteropServices; using System.Threading; using System.Windows.Forms;

public class FvSplash : Form {
  // Visual simples: cartao azul-escuro, nome em branco, uma linha de status, barra fina e versao.
  static readonly Color Bg = Color.FromArgb(31, 34, 46), Fg = Color.FromArgb(244, 245, 248), Dim = Color.FromArgb(150, 156, 172),
    Faint = Color.FromArgb(96, 102, 120), Track = Color.FromArgb(48, 52, 68), Acc = Color.FromArgb(226, 35, 48);
  public bool Glitch = true;          // "animacoes ligadas": fade e entrada suave
  public double MinSeconds = 1.2;     // a abertura fica pelo menos isso na tela
  public string Version = "";
  // "Skip (Esc)": aparece no canto de cima quando definido; clique ou Esc disparam SkipRequested.
  public event EventHandler SkipRequested;
  string skipText = ""; Rectangle skipRect = Rectangle.Empty; bool skipHover;
  public string SkipText { get { return skipText; } set { UI(delegate { skipText = value ?? ""; Cursor = Cursors.Default; Invalidate(); }); } }
  void RaiseSkip() { if (skipText.Length > 0 && SkipRequested != null) SkipRequested(this, EventArgs.Empty); }
  string header, step = ""; double progress = -1; string progText = "";
  readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
  DateTime t0 = DateTime.Now, stepAt = DateTime.Now; bool closing; DateTime closeStart;
  Font fTitle, fSub, fSmall;

  public FvSplash(string header) {
    this.header = header;
    FormBorderStyle = FormBorderStyle.None; StartPosition = FormStartPosition.CenterScreen; ShowInTaskbar = true; TopMost = true;
    ClientSize = new Size(640, 232); BackColor = Bg; Text = "Fork Vega 8"; Opacity = 0;
    SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
    fTitle = new Font("Segoe UI Semibold", 26f); fSub = new Font("Segoe UI", 10f); fSmall = new Font("Segoe UI", 8.5f);
    timer.Interval = 16; timer.Tick += delegate { Tick(); };
    Shown += delegate { t0 = DateTime.Now; timer.Start(); };
    KeyPreview = true;
    KeyDown += delegate (object o, KeyEventArgs e) { if (e.KeyCode == Keys.Escape) RaiseSkip(); };
    MouseMove += delegate (object o, MouseEventArgs e) { bool h = skipText.Length > 0 && skipRect.Contains(e.Location); if (h != skipHover) { skipHover = h; Cursor = h ? Cursors.Hand : Cursors.Default; } };
    MouseClick += delegate (object o, MouseEventArgs e) { if (skipText.Length > 0 && skipRect.Contains(e.Location)) RaiseSkip(); };
  }
  double Secs { get { return (DateTime.Now - t0).TotalSeconds; } }
  static double Ease(double t) { t = Math.Max(0, Math.Min(1, t)); return 1 - Math.Pow(1 - t, 3); }

  // Chamadas de qualquer thread.
  void UI(Action a) { try { if (IsDisposed) return; if (InvokeRequired) BeginInvoke(a); else a(); } catch { } }
  public void Step(string text) { UI(delegate { step = text; stepAt = DateTime.Now; }); }
  public void SetProgress(double p, string text) { UI(delegate { progress = p; progText = text ?? ""; }); }
  public void SetHeader(string text) { UI(delegate { header = text; }); }
  public void Finish() { UI(delegate { if (!closing) { closing = true; closeStart = DateTime.Now; } }); }

  public static FvSplash RunOnThread(string header, bool animate) {
    FvSplash s = null; ManualResetEvent ready = new ManualResetEvent(false);
    Thread t = new Thread(delegate () {
      s = new FvSplash(header); s.Glitch = animate; s.HandleCreated += delegate { ready.Set(); };
      Application.Run(s);
    });
    t.IsBackground = true; t.SetApartmentState(ApartmentState.STA); t.Start(); ready.WaitOne(3000);
    return s;
  }
  double CloseT() { if (!closing) return 0; double wait = Math.Max(0, MinSeconds - (closeStart - t0).TotalSeconds); return (DateTime.Now - closeStart).TotalSeconds - wait; }

  void Tick() {
    if (closing) {
      double c = Glitch ? CloseT() / 0.22 : (CloseT() > 0 ? 1 : 0);
      if (c >= 1) { timer.Stop(); Close(); return; }
      if (c > 0) Opacity = 1 - Ease(c);
    } else Opacity = Glitch ? Ease(Secs / 0.22) : 1;
    Invalidate();
  }

  protected override void OnPaint(PaintEventArgs e) {
    Graphics g = e.Graphics; int W = ClientSize.Width, H = ClientSize.Height;
    g.Clear(Bg); g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
    TextFormatFlags L = TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis;
    // nome: entra subindo 8 px
    int rise = Glitch ? (int)(8 * (1 - Ease(Secs / 0.35))) : 0;
    TextRenderer.DrawText(g, "FORK VEGA 8", fTitle, new Point(44, 40 + rise), Fg, TextFormatFlags.NoPadding);
    TextRenderer.DrawText(g, header, fSub, new Rectangle(46, 92 + rise, W - 92, 20), Dim, L);
    // etapa atual (aparece suave quando muda)
    double st = Glitch ? Ease((DateTime.Now - stepAt).TotalSeconds / 0.18) : 1;
    Color sc = Color.FromArgb((int)(255 * st), Dim);
    TextRenderer.DrawText(g, step, fSmall, new Rectangle(46, H - 62, W - 240, 18), sc, L);
    if (progText.Length > 0) TextRenderer.DrawText(g, progText, fSmall, new Rectangle(W - 236, H - 62, 190, 18), Dim, L | TextFormatFlags.Right);
    // barra fina: correndo (sem numero) ou porcentagem real
    int bx = 46, by = H - 38, bw = W - 92;
    using (SolidBrush tb = new SolidBrush(Track)) g.FillRectangle(tb, bx, by, bw, 2);
    using (SolidBrush ab = new SolidBrush(Acc)) {
      if (progress < 0) { int seg = 96; double ph = (Secs * 0.6) % 1.0; int x = bx + (int)((bw + seg) * ph) - seg;
        int x0 = Math.Max(bx, x), x1 = Math.Min(bx + bw, x + seg); if (x1 > x0) g.FillRectangle(ab, x0, by, x1 - x0, 2); }
      else g.FillRectangle(ab, bx, by, (int)(bw * Math.Min(1, progress)), 2);
    }
    if (skipText.Length > 0) {
      Size ts = TextRenderer.MeasureText(g, skipText, fSmall, Size.Empty, TextFormatFlags.NoPadding);
      skipRect = new Rectangle(W - 46 - ts.Width - 20, 38, ts.Width + 20, 26);
      using (SolidBrush pb = new SolidBrush(skipHover ? Color.FromArgb(60, 64, 82) : Track)) g.FillRectangle(pb, skipRect);
      TextRenderer.DrawText(g, skipText, fSmall, skipRect, Fg, TextFormatFlags.NoPadding | TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
    } else if (Version.Length > 0) TextRenderer.DrawText(g, Version, fSmall, new Rectangle(W - 160, 44, 114, 18), Faint, L | TextFormatFlags.Right);
  }
}

// Ajuda para a opcao "Full screen": aperta F11 so se a janela do jogo estiver na frente.
public static class FvWin {
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  public static bool Visible(IntPtr h) { return h != IntPtr.Zero && IsWindowVisible(h); }
  public static bool PressF11(IntPtr h) {
    SetForegroundWindow(h); Thread.Sleep(200);
    if (GetForegroundWindow() != h) return false;
    keybd_event(0x7A, 0x57, 0, UIntPtr.Zero); Thread.Sleep(30); keybd_event(0x7A, 0x57, 2, UIntPtr.Zero);
    return true;
  }
}
'@
}
$SplashOn = ([string](Get-P $cfg 'Splash' '1') -ne '0') -and -not $TestDir
$AnimOn = ([string](Get-P $cfg 'Anim' '1') -ne '0')
$FirstRun = -not (Test-Path $ConfigFile)
$bootSplash = $null
if ($SplashOn) { try { $bootSplash = [FvSplash]::RunOnThread('Starting launcher', $AnimOn); $bootSplash.Version = 'v2.2.2 Memory Preview'; $bootSplash.Step('Settings loaded') } catch { $bootSplash = $null } }
function Boot-Step($t) { if ($bootSplash) { $bootSplash.Step($t) } }
if (Test-Path $VictoryExe) { Boot-Step 'Runtime detected' }

Boot-Step 'Loading interface'
$AppVersion = '2.2.2 Memory Preview'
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

$Th = @{ Bg=[FvTheme]::Bg; Side=[FvTheme]::Side; Card=[FvTheme]::Card; Line=[FvTheme]::Line; Field=[FvTheme]::Field
        Fg=[FvTheme]::Fg; Dim=[FvTheme]::Dim; Faint=[FvTheme]::Faint; Acc=[FvTheme]::Acc; Ok=[FvTheme]::Ok; Err=[FvTheme]::Err }
function Fnt($name, $size) { New-Object Drawing.Font($name, [single]$size) }
$Fo = @{ Title=(Fnt 'Segoe UI Semibold' 18); Sub=(Fnt 'Segoe UI' 10); RowT=(Fnt 'Segoe UI Semibold' 10.5); RowD=(Fnt 'Segoe UI' 9)
        Btn=(Fnt 'Segoe UI Semibold' 10); Small=(Fnt 'Segoe UI' 9); Nav=(Fnt 'Segoe UI' 10.5); Brand=(Fnt 'Segoe UI Black' 15)
        Play=(Fnt 'Segoe UI Black' 13); Cap=(Fnt 'Segoe UI' 9.5); Mono=(Fnt 'Consolas' 10); StT=(Fnt 'Segoe UI Semibold' 10) }
$Glyph = @{ Ez=[char]0xEA80; Perfis=[char]0xE77B; Tela=[char]0xE7F4; Efeitos=[char]0xE790; Sombras=[char]0xE708; Distancia=[char]0xE707; Mundo=[char]0xE909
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

$form = New-Object FvForm -Property @{ Text='Fork Vega 8'; ClientSize=(Z 1200 780); MinimumSize=(Z 1100 720); StartPosition='CenterScreen'; BackColor=$Th.Side; ForeColor=$Th.Fg; Font=$Fo.Sub }
$icoFile = Join-Path $AppDir 'icon.ico'; if (Test-Path $icoFile) { try { $form.Icon = New-Object Drawing.Icon $icoFile } catch {} }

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
function Fit-Nav { if ($pageKeys.Count) { $h = [Math]::Max(28, [Math]::Min(40, [int][Math]::Floor(($nav.Height - 8) / $pageKeys.Count) - 4)); if ($nav.ItemHeight -ne $h) { $nav.ItemHeight = $h; $nav.Invalidate() } } }
$nav.Add_Resize({ Fit-Nav })
$sideFoot = New-Object Windows.Forms.Panel -Property @{ Dock='Bottom'; Height=56; BackColor=$Th.Side }
$sideFoot.Controls.Add((New-Object Windows.Forms.Panel -Property @{ Dock='Top'; Height=1; BackColor=$Th.Line }))
$sideFoot.Controls.Add((New-Lbl "v$AppVersion" $Fo.Small $Th.Faint 28 19 110 20))
$gh = New-Btn 'GitHub' $null 136 12 72 32 'ghost'; $gh.Font = $Fo.Small
$gh.Add_Click({ Start-Process 'https://github.com/miglisle/forkvega8' })
$sideFoot.Controls.Add($gh)
$sideP.Controls.Add($nav); $sideP.Controls.Add($sideFoot); $sideP.Controls.Add($brand)
$sideP.Controls.Add((New-Object Windows.Forms.Panel -Property @{ Dock='Right'; Width=1; BackColor=$Th.Line }))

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
function Show-Page($name) {
  $i = $pageKeys.IndexOf($name); if ($nav.Selected -ne $i) { $nav.Selected = $i; return }   # o evento da lista chama Show-Page de novo
  $r = Page-Rect; $new = $pages[$name]
  foreach ($k in $pages.Keys) { if ($k -ne $name) { $pages[$k].Visible = $false } }
  $new.Bounds = $r; $new.Visible = $true; $new.AutoScrollPosition = (P 0 0); Fit-Page $new
  $head.Text = $pageTitles[$name]; $headNote.Text = $pageNotes[$name]
  if ($name -eq 'Ez') { Sync-Ez; Show-EzStep 0 -NoAnim }
  Invoke-Anim 'page' 200 { param($t)
    $new.Left = $r.X + [int](24 * (1 - $t))
    $head.ForeColor = [FvTheme]::Lerp($Th.Bg, $Th.Fg, $t); $headNote.ForeColor = [FvTheme]::Lerp($Th.Bg, $Th.Dim, $t) }.GetNewClosure() $null
}
$nav.Add_SelectedChanged({ Show-Page $pageKeys[$nav.Selected] })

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

$SegW = 200
function Add-Seg($panel, $label, $note, [string[]]$names, $key = '') {
  $row = New-Row $panel $label $note $SegW
  $val = New-Btn '' $null (Right-X $SegW) 16 $SegW 40 'field'; $val.Anchor = 'Top,Right'
  $row.Controls.Add($val)
  $st = [pscustomobject]@{ Index = 0; Btns = @(); Names = $names; Value = $val; Row = $row; Open = $false; Key = $key }
  for ($i = 0; $i -lt $names.Count; $i++) {
    $stepPx = if ($names.Count -gt 5) { 108 } else { 120 }
    $b = New-Btn $names[$i] $null ($Me.Text + $i * $stepPx) 72 ($stepPx - 8) 36; $b.Font = $Fo.Small; $b.Visible = $false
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
function Get-SlideIdx($c) { $b = $c.Bar.Value; if ($b -eq 0) { -1 } elseif ($c.Rev) { $c.Steps.Count - $b } else { $b - 1 } }
function Set-SlideIdx($c, [int]$i) { if ($i -lt 0 -or $i -ge $c.Steps.Count) { $c.Bar.Value = 0 } elseif ($c.Rev) { $c.Bar.Value = $c.Steps.Count - $i } else { $c.Bar.Value = $i + 1 } }
$SlW = 224; $PillW = 104
function Add-Slider($panel, $label, $note, $steps, $def, [bool]$rev = $false) {
  $row = New-Row $panel $label $note ($SlW + $Me.Gap + $PillW)
  $tb = New-Object FvSlider -Property @{ Size=(Z $SlW 32); Location=(P (Right-X ($SlW + $Me.Gap + $PillW)) 20); Anchor='Top,Right' }; $tb.Maximum = $steps.Count
  $val = New-Btn '' $null (Right-X $PillW) 18 $PillW 36; $val.Font = $Fo.Small; $val.Anchor = 'Top,Right'
  $st = [pscustomobject]@{ Bar=$tb; Steps=$steps; Def=$def; Label=$val; Rev=$rev }
  $upd = { if ($st.Bar.Value -eq 0) { $st.Label.Text = "Default ($($st.Def))"; $st.Label.TextColor = $Th.Dim } else { $i = if ($st.Rev) { $st.Steps.Count - $st.Bar.Value } else { $st.Bar.Value - 1 }; $st.Label.Text = $st.Steps[$i].ToString($inv); $st.Label.TextColor = $Th.Fg }; $st.Label.Invalidate() }.GetNewClosure()
  $tb.Add_ValueChanged($upd)
  $val.Add_Click({ $st.Bar.Value = 0 }.GetNewClosure())   # clicar no valor volta ao padrao
  $row.Controls.AddRange(@($tb,$val)); & $upd
  return $st
}

Boot-Step 'Building pages'
$pEz   = New-Page 'Ez' 'Five steps to get started. Changes are saved automatically.' 'EZ Setup'
$pPerf = New-Page 'Perfis' 'Choose a starting point, then fine-tune individual settings.' 'Profile'
$pTela = New-Page 'Tela' 'Resolution, scaling and overlay settings apply at the next launch.' 'Display'
$pEf   = New-Page 'Efeitos' 'Run each effect every frame, every two or four frames, or turn it off.' 'Effects'
$pSom  = New-Page 'Sombras' 'Choose which shadows to draw and how often to update them.' 'Shadows'
$pDist = New-Page 'Distancia' 'Move right to retain more detail at a distance.' 'Distance'
$pMun  = New-Page 'Mundo' 'Adjust visibility distances for different groups of objects.' 'World'
$pImg  = New-Page 'Imagem' 'Adjust lighting, textures, sharpness and frame rate.' 'Image'
$pJogo = New-Page 'Jogo' 'Configure input, audio and the trainer.' 'Game'
$pDes  = New-Page 'Desempenho' 'Change one setting at a time and compare frame times.' 'Performance'
$pBoost= New-Page 'Boost' 'Experimental optimizations. Revert the last change if artifacts appear.' 'Boost'
$pAv   = New-Page 'Avancado' 'Return runtime settings, translation and environment overrides.' 'Advanced'
$pageOf = @{ 'Distancia'=$pDist; 'Mundo'=$pMun; 'Imagem'=$pImg; 'Jogo'=$pJogo; 'Boost'=$pBoost; 'Tela'=$pTela; 'Desempenho'=$pDes; 'Sombras'=$pSom; 'Avancado'=$pAv }

$presetRow = New-Row $pPerf 'Presets' 'Apply a set of settings and save automatically.' 0
$presetRow.Height = $Me.Row + 52
$px = $Me.Text
foreach ($name in $Presets.Keys) {
  $b = New-Btn $name $null $px 72 160 36; $b.Font = $Fo.Small
  $n = $name; $b.Add_Click({ Apply-Preset $n }.GetNewClosure()); $presetRow.Controls.Add($b); $px += 168
}
$myW = 208 + 8 + 112 + 8 + 112
$myRow = New-Row $pPerf 'My profiles' 'Save and load custom settings.' $myW
$profBox = New-Object FvCard -Property @{ Location=(P (Right-X $myW) 16); Size=(Z 208 40); Anchor='Top,Right' }; $profBox.Fill = $Th.Field; $profBox.Radius = 8
$cbProf = New-Object Windows.Forms.TextBox -Property @{ BorderStyle='None'; BackColor=$Th.Field; ForeColor=$Th.Fg; Font=$Fo.Sub; Location=(P 12 11); Width=184; Anchor='Left,Right,Top' }
$profBox.Controls.Add($cbProf)
$bLoadP = New-Btn 'Load' ([char]0xE8E5) (Right-X 232) 16 112 40; $bLoadP.Anchor = 'Top,Right'
$bSaveP = New-Btn 'Save' ([char]0xE74E) (Right-X 112) 16 112 40; $bSaveP.Anchor = 'Top,Right'
$myRow.Controls.AddRange(@($profBox,$bLoadP,$bSaveP))
$profMenu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin=$false; Font=$Fo.Sub; BackColor=$Th.Field; ForeColor=$Th.Fg }
$profMenu.Renderer = New-Object Windows.Forms.ToolStripProfessionalRenderer (New-Object FvMenuColors)
$defRow = New-Row $pPerf 'Reset all settings' 'Restore default effects and values.' 160
$bDef = New-Btn 'Reset' ([char]0xE777) (Right-X 160) 16 160 40; $bDef.Anchor = 'Top,Right'
$defRow.Controls.Add($bDef)

$script:chapterHome = Join-Path $AppDir 'capitulos\partidas'
if ($TestDir) { $script:chapterHome = Join-Path $TestDir 'partidas' }
function Read-StoryChoice {
  $path = Join-Path $script:chapterHome 'atual.txt'
  if (!(Test-Path -LiteralPath $path)) { return 0 }
  $digit = [IO.File]::ReadAllText($path).Trim()
  if ($digit -notmatch '^[0-5]$') { throw 'Invalid chapter selection.' }
  return [int]$digit
}
function Resolve-StoryBranch([int]$n) {
  if ($n -lt 1 -or $n -gt 5) { throw 'Invalid chapter.' }
  $path = Join-Path $script:chapterHome "cap$n"
  $saves = Join-Path $path '7952987A\saves'
  $ok = $false
  if (Test-Path -LiteralPath $saves) {
    foreach ($slot in Get-ChildItem -LiteralPath $saves -Filter 'SARC*' -Directory -Recurse) {
      foreach ($v in Get-ChildItem -LiteralPath $slot.FullName -Directory -Filter 'v*') {
        if ($v.Name -match '^v\d+$' -and [IO.File]::Exists("$($v.FullName)\0") -and [IO.File]::Exists("$($v.FullName)\1") -and [IO.File]::Exists("$($v.FullName)\manifest")) { $ok=$true; break }
      }
    }
  }
  if (!$ok) { throw "Chapter $n is missing. Choose Original on the Game page." }
  return $path
}
function Set-StoryChoice([int]$n) {
  if ($n -ne 0) { [void](Resolve-StoryBranch $n) }
  $path = Join-Path $script:chapterHome 'atual.txt'
  if ($n -eq 0 -and !(Test-Path -LiteralPath $path)) { return }
  $tmp = $path+'.'+[Guid]::NewGuid().ToString('N')
  [IO.File]::WriteAllText($tmp,[string]$n)
  if ([IO.File]::Exists($path)) { [IO.File]::Replace($tmp,$path,[NullString]::Value) } else { [IO.File]::Move($tmp,$path) }
}
function Set-StoryEnvironment($launch) {
  $choice=Read-StoryChoice
  if (Test-Path -LiteralPath $script:chapterHome) { $launch['VICTORY_FV_CHAPTERS']=$script:chapterHome }
  if ($choice -gt 0) { $launch['VICTORY_DATA_DIR']=Resolve-StoryBranch $choice }
}
function Update-StoryControl {
  try {
    $choice=Read-StoryChoice
    Set-Seg $chapterCtl $choice
    if($choice -gt 0) { $chapterCtl.Row.NoteLbl.Text="Chapter $choice uses a separate save. Original resumes your story." }
    else { $chapterCtl.Row.NoteLbl.Text='Chapter saves are optional and not bundled.' }
  } catch { $chapterCtl.Row.NoteLbl.Text='Select Original to restore the default.' }
}
$chapterCtl=Add-Seg $pJogo 'Story chapters' 'Requires separate chapter saves.' @('Original','Chapter 1','Chapter 2','Chapter 3','Chapter 4','Chapter 5') 'StorySlot'
foreach ($choiceBtn in $chapterCtl.Btns) {
  $choiceBtn.Add_Click({
    try {
      Set-StoryChoice $chapterCtl.Index
      Set-Status 'ok' 'Save selected' ($chapterCtl.Value.Text+' on launch.')
    } catch { Set-Status 'error' 'Selection not saved' $_.Exception.Message }
    Update-StoryControl
  })
}
Update-StoryControl

$optCtl = @{}
foreach ($o in $Opts) {
  $names = if ($o.Names) { $o.Names } else { $o.Vals }
  $s = Add-Seg $pageOf[$o.Page] $o.Name $o.Note $names $o.Key
  $cur = [string](Get-P $cfg $o.Key $o.Def); $i = [array]::IndexOf($o.Vals, $cur); if ($i -lt 0) { $i = [array]::IndexOf($o.Vals, $o.Def) }
  Set-Seg $s $i; $optCtl[$o.Key] = $s
}
$ezSteps = @('Game','Display','Input and audio','Performance','Finish')
$ezRows = @{}; for ($i = 0; $i -lt 5; $i++) { $ezRows[$i] = New-Object Collections.ArrayList }
$ezCtl = [ordered]@{}; $script:ezStep = 0; $script:ezPreset = $null; $script:ezGame = $null
function Add-EzRow($step, $row) { [void]$ezRows[$step].Add($row); $row.Visible = $false }
$ezTrack = New-Object FvCard -Property @{ Size=(Z $RowW0 72); Margin=(New-Object Windows.Forms.Padding(0,0,0,$Me.Gap)) }
$ezPills = @()
for ($i = 0; $i -lt 5; $i++) {
  $b = New-Btn "$($i + 1)  $($ezSteps[$i])" $null (24 + $i * 156) 18 148 36; $b.Font = $Fo.Small
  $n = $i; $b.Add_Click({ Show-EzStep $n }.GetNewClosure()); $ezTrack.Controls.Add($b); $ezPills += $b
}
$pEz.Controls.Add($ezTrack)
$ezGameRow = New-Row $pEz 'Game executable' $GameExe 128 ([char]0xE7FC)
$bEzGame = New-Btn 'Change' ([char]0xE8E5) (Right-X 128) 16 128 40; $bEzGame.Anchor = 'Top,Right'; $ezGameRow.Controls.Add($bEzGame)
$bEzGame.Add_Click({
  $d = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Select game_scarlett_master.exe'; Filter = 'Executable|*.exe' }
  if ($d.ShowDialog() -eq 'OK') {
    $script:ezGame = $d.FileName; $ezGameRow.NoteLbl.Text = $d.FileName; $script:GameExe = $d.FileName
    if (-not $TestDir) { [IO.File]::WriteAllText($PathsFile, (@{ Jogo = $script:GameExe } | ConvertTo-Json), (New-Object Text.UTF8Encoding $false)) }
    Set-Status 'ok' 'Game changed' 'Saved.'
  }
})
Add-EzRow 0 $ezGameRow
function Add-EzSeg($step, $key) {
  $o = $Opts | ? Key -eq $key; $names = if ($o.Names) { $o.Names } else { $o.Vals }
  $st = Add-Seg $pEz $o.Name $o.Note $names; $ezCtl[$key] = $st; Add-EzRow $step $st.Row
  $k = $key; foreach ($b in $st.Btns) { $b.Add_Click({ Set-Seg $optCtl[$k] $ezCtl[$k].Index }.GetNewClosure()) }
}
Add-EzSeg 0 'Warm'
Add-EzSeg 1 'Output'; Add-EzSeg 1 'Zoom'; Add-EzSeg 1 'Hud'
Add-EzSeg 2 'Mnk'; Add-EzSeg 2 'MouseClip'; Add-EzSeg 2 'Audio'; Add-EzSeg 2 'Trainer'; Add-EzSeg 2 'Menu'
$ezPresetRow = New-Row $pEz 'Graphics preset' 'Adjust effects, distances and scaling together.' 0 ([char]0xEC4A)
$ezPresetRow.Height = $Me.Row + 52
$ezPresetBtns = @{}; $px = $Me.Text
foreach ($name in @('Keep current') + @($Presets.Keys)) {
  $b = New-Btn $name $null $px 72 144 36; $b.Font = $Fo.Small; $ezPresetRow.Controls.Add($b); $ezPresetBtns[$name] = $b; $px += 152
  $n = $name; $b.Add_Click({ Set-EzPreset $n; if ($n -ne 'Keep current') { Apply-Preset $n } }.GetNewClosure())
}
function Set-EzPreset($n) { $script:ezPreset = if ($n -eq 'Keep current') { $null } else { $n }; foreach ($k in $ezPresetBtns.Keys) { $ezPresetBtns[$k].Active = ($k -eq $n) } }
Add-EzRow 3 $ezPresetRow
$ezSumRow = New-Row $pEz 'Summary' 'Your changes are saved. Finish returns to Profile.' 0 ([char]0xE73E)
$ezSum = New-Lbl '' $Fo.Sub $Th.Fg $Me.Text 68 600 108 $ezSumRow.Fill; $ezSum.AutoEllipsis = $false; $ezSum.Anchor = 'Top,Left,Right'
$ezSumRow.Controls.Add($ezSum); $ezSumRow.Height = 188
Add-EzRow 4 $ezSumRow
$ezNav = New-Object FvCard -Property @{ Size=(Z $RowW0 72); Margin=(New-Object Windows.Forms.Padding(0,0,0,$Me.Gap)) }
$ezPos = New-Lbl '' $Fo.Sub $Th.Dim 24 26 200 22 $ezNav.Fill
$bEzBack = New-Btn 'Back' ([char]0xE72B) (Right-X 280) 16 112 40; $bEzBack.Anchor = 'Top,Right'
$bEzNext = New-Btn 'Next' ([char]0xE72A) (Right-X 160) 16 160 40 'primary'; $bEzNext.Anchor = 'Top,Right'
$bEzPlay = New-Btn 'Play' ([char]0xE768) (Right-X 344) 16 176 40; $bEzPlay.Anchor = 'Top,Right'; $bEzPlay.Visible = $false
$ezNav.Controls.AddRange(@($ezPos,$bEzBack,$bEzNext,$bEzPlay)); $pEz.Controls.Add($ezNav)
$bEzBack.Add_Click({ if ($script:ezStep -gt 0) { Show-EzStep ($script:ezStep - 1) } })
$bEzNext.Add_Click({ if ($script:ezStep -lt 4) { Show-EzStep ($script:ezStep + 1) } else { if (Apply-Ez) { Show-Page 'Perfis' } } })
$bEzPlay.Add_Click({ if (Apply-Ez) { $bPlay.PerformClick() } })

function Sync-Ez {   # comeca com o que esta valendo agora
  foreach ($k in $ezCtl.Keys) { Set-Seg $ezCtl[$k] $optCtl[$k].Index; if ($ezCtl[$k].Open) { Toggle-Seg $ezCtl[$k] } }
  $script:ezGame = $null; $ezGameRow.NoteLbl.Text = $GameExe; Set-EzPreset 'Keep current'
}
function Get-EzSummary {
  $v = @{}; foreach ($k in $ezCtl.Keys) { $v[$k] = $ezCtl[$k].Names[$ezCtl[$k].Index] }
  $jogo = if ($script:ezGame) { $script:ezGame } else { $GameExe }
  $perf = if ($script:ezPreset) { $script:ezPreset } else { 'keep current' }
  @("Game: $(Split-Path $jogo -Leaf)  ·  Prepare shaders: $($v.Warm)",
    "Resolution: $($v.Output)  ·  Full screen: $($v.Zoom)",
    "FPS panel: $($v.Hud)  ·  Sound: $($v.Audio)",
    "Keyboard and mouse: $($v.Mnk)  ·  Cursor lock: $($v.MouseClip)  ·  Trainer: $($v.Trainer)",
    "Numpad 0 menu: $($v.Menu)  ·  Graphics preset: $perf") -join "`r`n"
}
function Show-EzStep([int]$n, [switch]$NoAnim) {
  $script:ezStep = $n
  for ($i = 0; $i -lt 5; $i++) { $ezPills[$i].Active = ($i -eq $n); foreach ($r in $ezRows[$i]) { $r.Visible = ($i -eq $n) } }
  if ($n -eq 4) { $ezSum.Text = Get-EzSummary }
  $ezPos.Text = "Step $($n + 1) of 5 · $($ezSteps[$n])"
  $bEzBack.Enabled = ($n -gt 0); $bEzNext.Text = if ($n -eq 4) { 'Finish' } else { 'Next' }
  $bEzNext.Glyph = [string][char]$(if ($n -eq 4) { 0xE73E } else { 0xE72A }); $bEzPlay.Visible = ($n -eq 4)
  $bEzBack.Left = $ezNav.Width - $Me.In - $(if ($n -eq 4) { 160 + 8 + 176 + 8 + 112 } else { 160 + 8 + 112 })
  $pEz.Controls.SetChildIndex($ezNav, $pEz.Controls.Count - 1); Fit-Page $pEz
  if ($NoAnim) { return }
  $r = Page-Rect; $pg = $pEz
  Invoke-Anim 'ezstep' 180 { param($t) $pg.Left = $r.X + [int](16 * (1 - $t)) }.GetNewClosure() $null
}
function Apply-Ez {   # as escolhas ja valeram ao clicar; aqui so garante e salva
  foreach ($k in $ezCtl.Keys) { Set-Seg $optCtl[$k] $ezCtl[$k].Index }
  if ($script:ezGame) {
    $script:GameExe = $script:ezGame
    if (-not $TestDir) { [IO.File]::WriteAllText($PathsFile, (@{ Jogo = $script:GameExe } | ConvertTo-Json), (New-Object Text.UTF8Encoding $false)) }
  }
  $ok = Save-All
  if ($ok) { Set-Status 'ok' 'Setup complete' 'Settings saved.' }
  return $ok
}

$rateCodes = 0,2,4,1
$skipObj = Get-P $menu 'Skip' $null; $rateObj = Get-P $menu 'Rate' $null
$groupCtl = @{}
foreach ($g in $Groups) {
  $gp = if ($ShadowGroups -contains $g[0]) { $pSom } else { $pEf }
  $s = Add-Seg $gp $g[1] $g[2] @('Always','Every 2','Every 4','Off')
  $r = Get-P $rateObj $g[0] $null
  if ($null -eq $r) { $off = Get-P $skipObj $g[0] ($DefaultOff -contains $g[0]); $r = if ($off) { 1 } else { 0 } }
  Set-Seg $s ([array]::IndexOf($rateCodes,[int]$r)); $groupCtl[$g[0]] = $s
}
$lightIds = [int[]]@(0,7,8,9,10,11,1,12,2,13,3,14,4,5,6)
function Menu-Index($key,[int]$idx) { if ($key -eq 'w_lights') { return [array]::IndexOf($lightIds,$idx) }; return $idx }
function Disk-Index($key,[int]$idx) { if ($key -eq 'w_lights' -and $idx -ge 0) { return $lightIds[$idx] }; return $idx }
$valObj = Get-P $menu 'Val' $null
$valCtl = @{}
foreach ($v in $Vals) {
  $page = $pageOf[$v.Page]; if (-not $page) { $page = $pJogo }
  $s = Add-Slider $page $v.Name ([string]$ValNotes[$v.Key]) $v.Steps $v.Def $v.Rev
  Set-SlideIdx $s (Menu-Index $v.Key (Get-P $valObj $v.Key -1)); $valCtl[$v.Key] = $s
}
$avHead = New-Row $pAv 'Environment overrides' 'One NAME=value per line. These override other settings.' 0 ([char]0xE943)
$avCard = New-Object FvCard -Property @{ Size=(Z $RowW0 320); Margin=(New-Object Windows.Forms.Padding(0,0,0,$Me.Gap)) }
$tx = New-Object Windows.Forms.TextBox -Property @{ Multiline=$true; ScrollBars='None'; Location=(P 24 16); Size=(Z ($RowW0 - 48) 288); BackColor=$Th.Card; ForeColor=$Th.Fg; BorderStyle='None'; Font=$Fo.Mono; Anchor='Top,Left,Right,Bottom'; Text=(([string]$cfg.Extra) -replace ';',";`r`n") }
$avCard.Controls.Add($tx); $pAv.Controls.Add($avCard)

$pDiag = New-Page 'Diagnostico' 'Performance data from the latest session log.' 'Diagnostics'
$diagRow = New-Row $pDiag 'Session logs' 'Last 20 sessions' 432
$bDiag = New-Btn 'Read latest log' ([char]0xE72C) (Right-X 168) 16 168 40; $bDiag.Anchor = 'Top,Right'
$diagRow.Controls.Add($bDiag)
$diagCard = New-Object FvCard -Property @{ Size=(Z $RowW0 440); Margin=(New-Object Windows.Forms.Padding(0,0,0,$Me.Gap)) }
$diag = New-Object Windows.Forms.TextBox -Property @{ Multiline=$true; ReadOnly=$true; ScrollBars='None'; Location=(P 24 16); Size=(Z ($RowW0 - 48) 408); BackColor=$Th.Card; ForeColor=$Th.Fg; BorderStyle='None'; Font=$Fo.Mono; Anchor='Top,Left,Right,Bottom'; Text='Click Read latest log.' }
$diagCard.Controls.Add($diag); $pDiag.Controls.Add($diagCard)
function Get-EndReason([string]$t) {
  $oom = ([regex]::Matches($t, '0x8007000E')).Count
  if ($t -match '887A0005|DEVICE_REMOVED|device removed') { return 'The graphics device stopped responding. Check memory usage.' }
  if ($t -match 'host GPU failure') { if ($oom) { return "Out of memory ($oom allocation errors)." } else { return 'Runtime GPU error.' } }
  if ($t -match 'title suspended; ending the title') { return 'Game closed normally.' }
  if ($oom -gt 50) { return "Possible memory issue ($oom allocation errors)." }
  if ($t -match 'panicked') { return 'Runtime panic.' }
  return 'Closed without a logged error.'
}
function Get-SessionLogs {
  Get-ChildItem (Join-Path $DataDir 'logs') -Directory -Filter 'jogo_*' -ErrorAction SilentlyContinue |
    ForEach-Object { Get-Item -LiteralPath (Join-Path $_.FullName 'run.log') -ErrorAction SilentlyContinue } |
    Sort-Object LastWriteTime -Descending | Select-Object -First 20 | ForEach-Object { $_.Directory }
}
function Read-Diag($dirPath) {
  $script:reportReady = $false
  $d = if ($dirPath) { Get-Item -LiteralPath $dirPath -ErrorAction SilentlyContinue } else { Get-SessionLogs | Select-Object -First 1 }
  if (-not $d -or -not (Test-Path "$($d.FullName)\run.log")) { $diag.Text = 'No session logs yet. Launch the game first.'; return }
  $fs = [IO.File]::Open("$($d.FullName)\run.log", 'Open', 'Read', 'ReadWrite'); $n = [Math]::Min($fs.Length, 6MB); [void]$fs.Seek(-$n, 'End')
  $buf = New-Object byte[] $n; [void]$fs.Read($buf, 0, $n); $fs.Close(); $t = [Text.Encoding]::UTF8.GetString($buf) -replace "\x1b\[[0-9;]*m",''
  $fpsL = [regex]::Matches($t, 'host: ([0-9.]+) fps, ([0-9.]+) ms/frame \(([0-9.]+) preparing.*?; ([0-9.]+) on the GPU; ([0-9.]+) copying back.*?\), ([0-9]+) draws/frame')
  $sub = [regex]::Matches($t, 'that thread worked ([0-9.]+) ms')
  $idle = [regex]::Matches($t, 'nothing of ours queued ([0-9.]+) ms \(the card about ([0-9.]+)% busy')
  $snap = [regex]::Matches($t, 'MB in [0-9]+ ranges of title buffers. copies \(([0-9.]+) MB snapshotted\)')
  $mem = [regex]::Matches($t, 'proc_priv=([0-9]+)MB ws=[0-9]+MB vram=([0-9]+)/([0-9]+)MB')
  function Med($ms, $g) { $a = @($ms | select -Last 40 | % { [double]::Parse($_.Groups[$g].Value, $inv) } | sort); if ($a.Count) { $mid = $a.Count -shr 1; ($a[$mid] + $a[($a.Count-1-$mid)]) / 2 } else { 0 } }
  $o = New-Object Text.StringBuilder
  [void]$o.AppendLine("Session: $($d.Name)")
  $tail = $t.Substring([Math]::Max(0, $t.Length - 400000))
  if (-not (Get-Process victory -ErrorAction SilentlyContinue)) { $script:lastReason = Get-EndReason $tail; [void]$o.AppendLine("Exit: $($script:lastReason)") }
  [void]$o.AppendLine('')
  if ($fpsL.Count) {
    $fps = Med $fpsL 1; $ms = Med $fpsL 2
    [void]$o.AppendLine(('Median FPS                 {0,8:0.0}' -f $fps)); [void]$o.AppendLine(('Frame time               {0,8:0} ms' -f $ms))
    [void]$o.AppendLine(('  CPU preparation              {0,8:0} ms' -f (Med $fpsL 3))); [void]$o.AppendLine(('  Copy back           {0,8:0} ms' -f (Med $fpsL 5)))
    [void]$o.AppendLine(('  GPU wait             {0,8:0} ms' -f (Med $fpsL 4))); [void]$o.AppendLine(('Draws per frame            {0,8:0}' -f (Med $fpsL 6)))
  }
  if ($sub.Count)  { [void]$o.AppendLine(('Submission thread      {0,8:0} ms per frame' -f (Med $sub 1))) }
  if ($idle.Count) { [void]$o.AppendLine(('GPU busy                   {0,8:0} %' -f (Med $idle 2))); [void]$o.AppendLine(('GPU waiting for CPU    {0,8:0} ms per frame' -f (Med $idle 1))) }
  if ($snap.Count) { [void]$o.AppendLine(('CPU snapshot size      {0,8:0} MB per frame' -f (Med $snap 1))) }
  if ($mem.Count)  { $m = $mem[$mem.Count-1]; [void]$o.AppendLine(('Private memory             {0,8:0.0} GB' -f ([double]$m.Groups[1].Value/1024))); [void]$o.AppendLine(('Video memory / budget     {0:0.0} / {1:0.0} GB' -f ([double]$m.Groups[2].Value/1024), ([double]$m.Groups[3].Value/1024))) }
  if ($mem.Count) {
    $peak = ($mem | ForEach-Object { [int]$_.Groups[2].Value } | Measure-Object -Maximum).Maximum
    $over = @($mem | Where-Object { [int]$_.Groups[3].Value -gt 0 -and [int]$_.Groups[2].Value -gt [int]$_.Groups[3].Value }).Count
    [void]$o.AppendLine("Peak VRAM: $peak MB | Over budget: $over of $($mem.Count) samples")
  }
  [void]$o.AppendLine('Window: last 6 MiB of log. Medians use up to 40 samples.')
  $script:reportReady = $true
  $diag.Text = $o.ToString()
}
function Show-Report($folder) {
  try {
    Read-Diag $folder
    if ($script:reportReady) { Set-Status 'info' 'Diagnostics updated' 'Report ready to copy.' }
    else { Set-Status 'info' 'No report available' 'Launch the game first.' }
  } catch { $diag.Text = 'Cannot read this log. Try again.'; Set-Status 'error' 'Log unavailable' $_.Exception.Message }
}
$bDiag.Add_Click({ Show-Report $null })
$bHistory = New-Btn 'History' $null (Right-X 432) 16 112 40
$bCopy = New-Btn 'Copy report' $null (Right-X 312) 16 136 40
foreach ($button in $bHistory,$bCopy) { $button.Anchor = 'Top,Right'; $diagRow.Controls.Add($button) }
$historyMenu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin=$false; Font=$Fo.Sub; BackColor=$Th.Field; ForeColor=$Th.Fg }
$historyMenu.Renderer = New-Object Windows.Forms.ToolStripProfessionalRenderer (New-Object FvMenuColors)
$bHistory.Add_Click({
  $historyMenu.Items.Clear()
  foreach ($entry in Get-SessionLogs) {
    $item = $historyMenu.Items.Add($entry.Name); $item.ForeColor = $Th.Fg
    $item.Tag = $entry.FullName; $item.Add_Click({ Show-Report $this.Tag })
  }
  if (!$historyMenu.Items.Count) { Show-Report $null; return }
  $historyMenu.Show($bHistory,(P 0 44))
})
$bCopy.Add_Click({
  if (!$script:reportReady) { Set-Status 'info' 'Select a session' 'Read a log first.'; return }
  try { [Windows.Forms.Clipboard]::SetText($diag.Text); Set-Status 'ok' 'Report copied' 'Paste it into a bug report.' }
  catch { Set-Status 'error' 'Clipboard busy' 'Try copying again.' }
})

$footP = New-Object Windows.Forms.Panel -Property @{ Dock='Bottom'; Height=96; BackColor=$Th.Bg }
$footP.Add_Paint({ param($s,$e) $pen = New-Object Drawing.Pen $Th.Line; $e.Graphics.DrawLine($pen, 32, 0, $s.Width - 32, 0); $pen.Dispose() })
$footGrid = New-Object Windows.Forms.TableLayoutPanel -Property @{ Dock='Fill'; ColumnCount=3; RowCount=1; BackColor=$Th.Bg; Padding=(New-Object Windows.Forms.Padding(32,20,32,20)) }
[void]$footGrid.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent', 100)))
[void]$footGrid.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('AutoSize')))
[void]$footGrid.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('AutoSize')))
[void]$footGrid.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent', 100)))
$stCard = New-Object FvCard -Property @{ Dock='Fill'; Margin=(New-Object Windows.Forms.Padding(0,0,24,0)) }; $stCard.Accent = $Th.Acc
$stIcon = New-Object FvStatusIcon -Property @{ Location=(P 16 16); Size=(Z 24 24) }
$stTitle = New-Lbl 'Ready' $Fo.StT $Th.Fg 52 8 300 20 $stCard.Fill; $stTitle.Anchor = 'Top,Left,Right'
$status = New-Lbl 'Adjust settings and press PLAY.' $Fo.Small $Th.Dim 52 28 300 20 $stCard.Fill; $status.Anchor = 'Top,Left,Right'
$bar = New-Object FvProgress -Property @{ Size=(Z 300 4); Location=(P 52 48); Visible=$false; Anchor='Top,Left,Right' }
$stCard.Controls.AddRange(@($stIcon,$stTitle,$status,$bar))
$stCard.Add_Resize({ $w = $stCard.Width - 68; $stTitle.Width = $w; $status.Width = $w; $bar.Width = $w })
$tips = New-Object Windows.Forms.ToolTip; $status.Add_TextChanged({ $tips.SetToolTip($status, $status.Text) })
$midBox = New-Object Windows.Forms.FlowLayoutPanel -Property @{ AutoSize=$true; WrapContents=$false; BackColor=$Th.Bg; Margin=(New-Object Windows.Forms.Padding(0,0,24,0)) }
$bPrep = New-Btn 'Prepare shaders' ([char]0xE72C) 0 0 176 56; $bPrep.Margin = New-Object Windows.Forms.Padding(0,0,8,0)
$bSave = New-Btn 'Save' ([char]0xE74E) 0 0 128 56; $bSave.Margin = New-Object Windows.Forms.Padding(0)
$midBox.Controls.AddRange(@($bPrep,$bSave))
$bPlay = New-Btn 'PLAY' ([char]0xE768) 0 0 192 56 'primary'; $bPlay.Font = $Fo.Play; $bPlay.GlyphSize = 13; $bPlay.Margin = New-Object Windows.Forms.Padding(0)
$footGrid.Controls.Add($stCard, 0, 0); $footGrid.Controls.Add($midBox, 1, 0); $footGrid.Controls.Add($bPlay, 2, 0)
$footP.Controls.Add($footGrid)
function Set-Status($kind, $title, $msg) {
  $stIcon.Kind = $kind; $stTitle.Text = $title; $status.Text = $msg
  $stCard.Accent = switch ($kind) { 'ok' { $Th.Ok } 'error' { $Th.Err } default { $Th.Acc } }
  Invoke-Anim $stTitle 220 { param($t) $stTitle.ForeColor = [FvTheme]::Lerp($Th.Card, $Th.Fg, $t); $status.ForeColor = [FvTheme]::Lerp($Th.Card, $Th.Dim, $t) } $null
}

$content.Controls.Add($host_); $content.Controls.Add($footP); $content.Controls.Add($header)
$form.Controls.Add($content); $form.Controls.Add($sideP); $form.Controls.Add($titleBar)

function Get-State {
  $s = @{ Cfg=@{}; Groups=@{}; Vals=@{} }
  foreach ($o in $Opts) { $s.Cfg[$o.Key] = $o.Vals[$optCtl[$o.Key].Index] }
  $s.Cfg['Extra'] = ((($tx.Text -split "[;\r\n]+") | ? { $_.Trim() } | % { $_.Trim() }) -join ';')
  foreach ($g in $Groups) { $s.Groups[$g[0]] = $rateCodes[$groupCtl[$g[0]].Index] }
  foreach ($v in $Vals) { $s.Vals[$v.Key] = Disk-Index $v.Key (Get-SlideIdx $valCtl[$v.Key]) }
  return $s
}
function Set-State($s, [switch]$ValuesAreSteps) {
  foreach ($k in @($s.Cfg.Keys)) {
    if ($k -eq 'Extra') { $tx.Text = ([string]$s.Cfg[$k]) -replace ';',";`r`n"; continue }
    $o = $Opts | ? Key -eq $k; if ($o) { $i = [array]::IndexOf($o.Vals, [string]$s.Cfg[$k]); if ($i -lt 0) { $i = [array]::IndexOf($o.Vals, $o.Def) }; Set-Seg $optCtl[$k] $i }
  }
  foreach ($k in @($s.Groups.Keys)) { if ($groupCtl[$k]) { Set-Seg $groupCtl[$k] ([array]::IndexOf($rateCodes, [int]$s.Groups[$k])) } }
  foreach ($k in @($s.Vals.Keys)) {
    $c = $valCtl[$k]; if (-not $c) { continue }
    if ($ValuesAreSteps) { Set-SlideIdx $c ([array]::IndexOf([double[]]$c.Steps, [double]$s.Vals[$k])) }
    else { Set-SlideIdx $c (Menu-Index $k $s.Vals[$k]) }
  }
}
function Apply-Preset($name) {
  $p = $Presets[$name]
  foreach ($g in $Groups) { if (-not $p.Groups.ContainsKey($g[0])) { $p.Groups[$g[0]] = if ($DefaultOff -contains $g[0]) { 1 } else { 0 } } }
  Set-State $p -ValuesAreSteps; Set-Status 'info' 'Preset applied' "“$name” applied and saved."
}
function Get-ProfileNames { if (Test-Path $ProfileDir) { @(Get-ChildItem $ProfileDir -Filter *.json | % BaseName) } else { @() } }
function Load-Profile($n) {
  $f = Join-Path $ProfileDir "$n.json"; if (-not (Test-Path -LiteralPath $f)) { Set-Status 'error' 'Profile not found' "No profile named “$n”."; return }
  $j = Read-Json $f; $s = @{ Cfg=@{}; Groups=@{}; Vals=@{} }
  foreach ($sec in 'Cfg','Groups','Vals') { $j.$sec.PSObject.Properties | % { $s[$sec][$_.Name] = $_.Value } }
  Set-State $s; $cbProf.Text = $n; Set-Status 'info' 'Profile loaded' "Loaded $n. Changes save automatically."
}
$bSaveP.Add_Click({
  $n = ($cbProf.Text -replace '[\\/:*?"<>|]','').Trim(); if (-not $n) { Set-Status 'error' 'Name required' 'Enter a name before saving.'; $cbProf.Focus(); return }
  New-Item -ItemType Directory -Force $ProfileDir | Out-Null; Write-Json (Join-Path $ProfileDir "$n.json") (Get-State); $cbProf.Text = $n
  Set-Status 'ok' 'Profile saved' "“$n” saved."
})
$bLoadP.Add_Click({
  $profMenu.Items.Clear()
  $names = Get-ProfileNames
  if (-not $names.Count) { Set-Status 'info' 'No saved profiles' 'Enter a name and click Save.'; return }
  foreach ($n in $names) { $it = $profMenu.Items.Add($n); $it.ForeColor = $Th.Fg; $nn = $n; $it.Add_Click({ Load-Profile $nn }.GetNewClosure()) }
  $profMenu.MinimumSize = Z $bLoadP.Width 0
  $profMenu.Show($bLoadP, (P 0 ($bLoadP.Height + 4)))
})
$bDef.Add_Click({
  foreach ($g in $Groups) { Set-Seg $groupCtl[$g[0]] $(if ($DefaultOff -contains $g[0]) { 3 } else { 0 }) }
  foreach ($k in $valCtl.Keys) { $valCtl[$k].Bar.Value = 0 }
  Set-Status 'info' 'Defaults restored' 'Default settings restored.'
})

function Save-All([switch]$Auto) {
  if (-not $TestDir -and (Get-Process victory -ErrorAction SilentlyContinue)) {
    if ($Auto) { return $false }
    [Windows.Forms.MessageBox]::Show('Close the game before saving or use the Numpad 0 menu.','Fork Vega 8') | Out-Null; return $false
  }
  $st = Get-State
  if (-not $Auto -or -not $script:autoBackup) {
    $bk = Join-Path $BackupRoot (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'); New-Item -ItemType Directory -Force $bk | Out-Null
    foreach ($f in $ConfigFile,$MenuFile,$SkipFile) { if (Test-Path $f) { Copy-Item $f $bk } }
    $script:autoBackup = Split-Path $bk -Leaf
    Get-ChildItem $BackupRoot -Directory | ? Name -match '^\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}$' | Sort-Object Name -Descending | Select-Object -Skip 20 | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
  }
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
  $script:savedSig = State-Sig $st
  if ($Auto) { Set-Status 'ok' 'Saved' "Saved automatically · backup in backups\$($script:autoBackup)." }
  else { Set-Status 'ok' 'Settings saved' "Backup in backups\$($script:autoBackup)." }
  return $true
}
function State-Sig($st) {
  $parts = foreach ($sec in 'Cfg','Groups','Vals') { foreach ($k in ($st[$sec].Keys | Sort-Object)) { "$sec.$k=$($st[$sec][$k])" } }
  $parts -join '|'
}
$script:savedSig = $null; $script:autoReady = $false; $script:autoWait = $false
$autoSave = New-Object Windows.Forms.Timer -Property @{ Interval = 700 }
$autoSave.Add_Tick({ try {
  if (-not $script:autoReady -or $script:prepping) { return }
  $sig = State-Sig (Get-State); if ($sig -eq $script:savedSig) { $script:autoWait = $false; return }
  if (-not $TestDir -and (Get-Process victory -ErrorAction SilentlyContinue)) {
    if (-not $script:autoWait) { $script:autoWait = $true; Set-Status 'info' 'Change queued' 'Will save when the game closes.' }
    return
  }
  $script:autoWait = $false; [void](Save-All -Auto)
} catch { $autoSave.Stop(); Write-Err "salvar automatico" $_ } })

function Get-LaunchEnv {
  $e = [ordered]@{}; foreach ($k in $baseEnv.Keys) { $e[$k] = $baseEnv[$k] }
  $c = $script:cfg
  $e['VICTORY_OUTPUT'] = $c.Output; $e['VICTORY_RENDER_SCALE'] = $c.Scale; $e['VICTORY_ANISO'] = $c.Aniso
  $e['VICTORY_SCRIPTHOOK'] = $c.Trainer; $e['VICTORY_MOUSE_CLIP'] = $c.MouseClip
  if ($c.Mnk -eq '0') { $e['VICTORY_MNK'] = '0' }   # sem teclado e mouse (so controle)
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
  . {
    $e['VICTORY_FV_TEXTURE_REUSE']='1'
    $e['VICTORY_POOL_FULLEST']='1'
    $e['VICTORY_POOL_SPARE_BLOCKS']='2'
  }
  foreach ($kv in ($c.Extra -split ';')) { $i = $kv.IndexOf('='); if ($i -gt 0) { $e[$kv.Substring(0,$i).Trim()] = $kv.Substring($i+1).Trim() } }
  . {
    $e['VICTORY_FV_RETURN'] = if ($c.FvReturn -eq '0') {'0'} else {'1'}
    $e['VICTORY_FV_TAPS'] = if ($c.FvTaps -eq '0' -or $c.Mnk -eq '0') {'0'} else {'1'}
    if ($c.FvRelay -in '1','2') { $e['VICTORY_RELAY'] = $c.FvRelay }
  }
  . {
    $e['VICTORY_FV_PLAN'] = if ($c.DrawPlan -eq '1') {'1'} else {'0'}
    $e['VICTORY_FV_SIGNATURES'] = if ($c.DrawSigs -eq '1') {'1'} else {'0'}
    $e['VICTORY_FV_CHUNK'] = if ($c.DrawChunk -in '512','2048') {$c.DrawChunk} else {'1024'}
  }
  & {
    if ($c.LabWide -in '2','3','4','6','8') { $e['VICTORY_WIDE_THREADS']=$c.LabWide }
    if ($c.LabFV_SIMD -eq '1') { $e['VICTORY_FV_SIMD']='1' }
    if ($c.LabFV_UNIQUE -eq '1') { $e['VICTORY_FV_UNIQUE']='1' }
    if ($c.LabFV_POOL -eq '1') { $e['VICTORY_FV_POOL']='1' }
    if ($c.LabFV_PRESSURE -eq '1') { $e['VICTORY_FV_PRESSURE']='1' }
    if ($c.LabVIEW_CACHE_FINE -eq '1') { $e['VICTORY_VIEW_CACHE_FINE']='1' } elseif ($c.LabVIEW_CACHE_FINE -eq 'off') { $e['VICTORY_VIEW_CACHE_FINE']='0' }
    if ($c.LabLOCKFREE_POOLS -eq '1') { $e['VICTORY_LOCKFREE_POOLS']='1' } elseif ($c.LabLOCKFREE_POOLS -eq 'off') { $e['VICTORY_LOCKFREE_POOLS']='0' }
  }
  return $e
}
function Start-Victory($vArgs, $log) {
  $e = Get-LaunchEnv
  if ($vArgs -like 'run *') { Set-StoryEnvironment $e }
  if (!$e['VICTORY_LOG']) { $e['VICTORY_LOG']='info' }
  $mode = 'runtime'
  $runExe = if ($FakeVictory) { $FakeVictory } else { Join-Path $AppDir "$mode\victory.exe" }
  if (!(Test-Path -LiteralPath $runExe)) { throw 'Selected runtime missing.' }
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    $inputStream = [IO.File]::OpenRead($runExe)
    try { $digest = [BitConverter]::ToString($sha.ComputeHash($inputStream)).Replace('-','') }
    finally { $inputStream.Dispose() }
  } finally { $sha.Dispose() }
  $meta = @("Mode=Return Memory Preview","SHA256=$digest")
  foreach ($k in $e.Keys) { if ($k -match '^VICTORY_(FV_|THIN_THREADS|RELAY$|WIDE_THREADS|LOCKFREE_POOLS|VIEW_CACHE_FINE|OUTPUT|RENDER_SCALE|LAND_THREADS|CARD_BUFFERS_MB|VRAM_BUDGET_MB|POOL_FULLEST|POOL_SPARE_BLOCKS)') { $meta += "$k=$($e[$k])" } }
  $meta | Set-Content -LiteralPath (Join-Path (Split-Path $log) 'teste10fps.txt') -Encoding UTF8
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $env:ComSpec
  $psi.Arguments = "/c `"`"$runExe`" $vArgs > `"$log`" 2>&1`""
  $psi.WorkingDirectory = Split-Path $runExe; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  foreach ($k in @($psi.EnvironmentVariables.Keys)) { if ($k -like 'VICTORY_*') { $psi.EnvironmentVariables.Remove($k) } }
  foreach ($k in $e.Keys) { $psi.EnvironmentVariables[$k] = [string]$e[$k] }
  return [Diagnostics.Process]::Start($psi)
}
function Get-WarmMode { $o = $Opts | ? Key -eq 'Warm'; [string]$o.Vals[$optCtl['Warm'].Index] }
function Get-PrepKey {
  $launch = Get-LaunchEnv
  $exe = if ($FakeVictory) { $FakeVictory } else { Join-Path $AppDir 'runtime\victory.exe' }
  $file = Get-Item -LiteralPath $exe
  return "$($file.FullName)|$($file.LastWriteTimeUtc.Ticks)|$($launch['VICTORY_CACHE_DIR'])|$(Get-WarmMode)"
}
function Stop-WarmTree {
  $proc = $script:warmProc
  if ($proc -and !$proc.HasExited) {
    & "$env:SystemRoot\System32\taskkill.exe" /PID $proc.Id /T /F | Out-Null
    if (!$proc.WaitForExit(3000)) { throw 'Shader preparation still running.' }
  }
}
function Start-Warm {
  $script:warmMode = Get-WarmMode
  $script:activeKey = Get-PrepKey
  $script:warmedThisSession = $null
  $logDir = Join-Path $DataDir ('logs\warm_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff')); New-Item -ItemType Directory -Force $logDir | Out-Null
  $script:warmLog = Join-Path $logDir 'warm.log'
  $script:doneFile = Join-Path (Get-LaunchEnv)['VICTORY_CACHE_DIR'] 'pipelines\warm-done.txt'
  $script:donePos = if (Test-Path $script:doneFile) { (Get-Item $script:doneFile).Length } else { 0 }
  $script:doneCount = 0; $script:toMake = -1
  $wArgs = if ($script:warmMode -eq 'all') { 'warm --jobs 6' } else { 'warm --used --again --jobs 6' }
  return Start-Victory $wArgs $script:warmLog
}
function Read-Shared($path) { try { $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite'); try { (New-Object IO.StreamReader $fs).ReadToEnd() } finally { $fs.Close() } } catch { '' } }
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
$script:playSplash = $null
$script:warmedThisSession = $null   # vira true quando uma preparacao termina; fechar o app zera
function Start-PlaySplash {
  $script:playSplash = $null
  if ($optCtl['Splash'].Index -ne 0) { return }
  $sp = New-Object FvSplash 'Starting game'; $sp.Glitch = [FvAnim]::Enabled; $sp.Version = "v$AppVersion"; $sp.MinSeconds = 0
  $sp.Add_SkipRequested({ Stop-Prep 'pular' })
  $sp.Show(); $sp.Step('Settings saved'); $script:playSplash = $sp
  Invoke-Anim 'formfade' 200 { param($t) $form.Opacity = 1 - $t } { $form.WindowState = 'Minimized'; $form.Opacity = 1 }
}
function Get-PlaySplash { $sp = $script:playSplash; if ($sp -and -not $sp.IsDisposed) { $sp } else { $null } }
function PS-Step($t) { $sp = Get-PlaySplash; if ($sp) { $sp.Step($t) } }
function PS-Progress([double]$p, $t) { $sp = Get-PlaySplash; if ($sp) { $sp.SetProgress($p, $t) } }
function PS-Finish { $sp = Get-PlaySplash; if ($sp) { $sp.Finish() }; $script:playSplash = $null }
function Restore-Form { if ($form.WindowState -eq 'Minimized') { $form.WindowState = 'Normal' }; $form.Opacity = 1; $form.Activate() }
function Start-Prep($thenPlay) {
  $script:warmThenPlay = $thenPlay
  $script:warmProc = Start-Warm; $script:warmStart = Get-Date
  $bPlay.Enabled = $false; $bSave.Enabled = $false
  $bPrep.Text = 'Stop'; $bPrep.Glyph = [string][char]0xE71A; $script:prepping = $true
  $bar.Value = 0; $bar.Style = 'Marquee'; $bar.Visible = $true
  Set-Status 'busy' 'Preparing shaders' 'Loading list...'
  PS-Step 'Preparing shaders'; PS-Progress -1 'loading list'; $sp = Get-PlaySplash; if ($sp) { $sp.SkipText = 'Skip (Esc)' }
  $warmWatch.Start()
}
function Stop-Prep($why) {
  if (-not $script:prepping) { return }
  $warmWatch.Stop(); $script:prepping = $false
  try { Stop-WarmTree } catch { $script:prepping = $true; $warmWatch.Start(); Set-Status 'error' 'Stop failed' 'Try again.'; return }
  $bar.Visible = $false; $sp = Get-PlaySplash; if ($sp) { $sp.SkipText = '' }
  Update-DoneCount; $msg = "Stopped at $($script:doneCount) shaders. Progress kept."
  if ($script:warmThenPlay) { PS-Step 'Preparation skipped'; Open-Game } else { End-Prep; Set-Status 'info' 'Preparation stopped' $msg }
}
function End-Prep {
  $script:prepping = $false; $bPrep.Glyph = [string][char]0xE72C
  $bPrep.Enabled = $true; $bPrep.Text = 'Prepare shaders'; $bSave.Enabled = $true; $bPlay.Enabled = $true
}
function Set-TrainerPreferences($path) {
  if (!(Test-Path -LiteralPath $path)) { return }
  $ini = [IO.File]::ReadAllText($path)
  $new = $ini -replace '(?m)^update_check=[^\r\n]*','update_check=0'
  if ($new -notmatch '(?m)^update_check=') { $new += [Environment]::NewLine + 'update_check=0' + [Environment]::NewLine }
  $new = $new -replace '(?m)^language=en-US\r?$', 'language=en-US'
  if ($ini -cne $new) { [IO.File]::WriteAllText($path,$new,(New-Object Text.UTF8Encoding($false))) }
}
function Start-Game {
  $env:FORKVEGA8_LANG='en'
  if (!$TestDir -and $script:cfg.Trainer -eq '1') {
    Set-TrainerPreferences (Join-Path $AppDir 'trainer\shvi\Kerosene\settings.ini')
  }
  $logDir = Join-Path $DataDir ('logs\jogo_lab_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff')); New-Item -ItemType Directory -Force $logDir | Out-Null
  $log = Join-Path $logDir 'run.log'
  [void](Start-Victory "run --execute --console series-s `"$GameExe`"" $log)
  if ($script:cfg.Menu -eq '1' -and -not (Get-Process modmenu -ErrorAction SilentlyContinue)) {
    $mm = Join-Path $AppDir 'modmenu\modmenu.exe'; $cache = Join-Path $DataDir 'cache'
    $mArgs = "--groups `"$SkipDir`" --skip `"$SkipFile`" --process victory --log `"$log`" --cache `"$cache`""
    $script:ownedMenu = Start-Process -FilePath $mm -WorkingDirectory (Split-Path $mm) -ArgumentList $mArgs -PassThru -WindowStyle Hidden
  }
  return $log
}

$bSave.Add_Click({ try { [void](Save-All) } catch { Write-Err "salvar" $_; Set-Status 'error' 'Could not save' 'See errors.log for details.' } })
$bPlay.Add_Click({
  try { Update-StoryControl; Set-StoryEnvironment @{} } catch { Set-Status 'error' 'Check the Game page' $_.Exception.Message; Show-Page 'Jogo'; return }
  try {
    if (Get-Process victory -ErrorAction SilentlyContinue) { [Windows.Forms.MessageBox]::Show('The game is already running.','Fork Vega 8') | Out-Null; return }
    if (Save-All) {
      Start-PlaySplash
      if ((Get-WarmMode) -ne '0' -and $script:warmedThisSession -ne (Get-PrepKey)) { Start-Prep $true }
      else { if ((Get-WarmMode) -ne '0') { PS-Step 'Shaders prepared this session' }; Open-Game }
    }
  } catch { Write-Err "jogar" $_; PS-Finish; Restore-Form; End-Prep; $bPlay.Enabled = $true; Set-Status 'error' 'Launch failed' 'See errors.log for details.' }
})
$bPrep.Add_Click({
  try {
    if (-not $script:prepping -and (Get-Process victory -ErrorAction SilentlyContinue)) { [Windows.Forms.MessageBox]::Show('Close the game before preparing shaders.','Fork Vega 8') | Out-Null; return }
    if ($script:prepping) { Stop-Prep 'parar'; return }
    if (Save-All) { Start-Prep $false }
  } catch { Write-Err "preparar" $_; End-Prep; Set-Status 'error' 'Shader preparation failed' 'See errors.log for details.' }
})
function Open-Game {
  $bar.Visible = $false; End-Prep
  $script:gameLog = Split-Path (Start-Game); $script:gameStart = Get-Date; $script:gameSeen = $false
  $bPlay.Enabled = $false; $bPlay.Text = 'RUNNING'; Set-Status 'busy' 'Launching game' 'This window returns when the game exits.'
  if (Get-PlaySplash) { PS-Step 'Launching game'; PS-Progress -1 '' }
  elseif ($form.WindowState -ne 'Minimized') { Invoke-Anim 'formfade' 250 { param($t) $form.Opacity = 1 - $t } { $form.WindowState = 'Minimized'; $form.Opacity = 1 } }
  $script:gwStart = Get-Date; $script:gwFound = $null; $script:gwTries = 0; $gameWin.Start()
  $watch.Start()
}
$warmWatch = New-Object Windows.Forms.Timer -Property @{ Interval = 1000 }
$warmWatch.Add_Tick({ try {
  if ($ProgressLog) { try { Add-Content $ProgressLog ("{0:HH:mm:ss} bar={1}/{2} {3} | {4}" -f (Get-Date), $bar.Value, $bar.Style, $bPrep.Text, $status.Text) } catch {} }
  $secs = [int]((Get-Date) - $script:warmStart).TotalSeconds
  $after = if ($script:warmThenPlay) { ' · game starts next' } else { '' }
  if ($script:toMake -lt 0) {
    $m = [regex]::Match((Read-Shared $script:warmLog), '; (\d+) to make,')
    if ($m.Success) { $script:toMake = [int]$m.Groups[1].Value; $bar.Style = 'Continuous'; $bar.Value = 0 }
  }
  $cap = if ($script:warmMode -eq 'all') { 4 * 3600 } else { 900 }
  if (-not $script:warmProc.HasExited -and $secs -lt $cap) {
    if ($script:toMake -gt 0) {
      Update-DoneCount
      $done = [Math]::Min($script:doneCount, $script:toMake)
      $bar.Value = [Math]::Min(990, [int](1000 * $done / $script:toMake))
      $pct = [int](100 * $done / $script:toMake)
      $eta = if ($done -ge 50 -and $secs -ge 10) { $left = ($script:toMake - $done) * $secs / $done; if ($left -ge 90) { " · ETA ~$([int][Math]::Ceiling($left / 60)) min" } else { " · ETA ~$([int]$left) s" } } else { '' }
      $status.Text = "$($done.ToString('N0')) of $($script:toMake.ToString('N0')) ($pct%)$eta$after"
      PS-Progress ($done / $script:toMake) "$($done.ToString('N0')) of $($script:toMake.ToString('N0')) ($pct%)$eta"
    } else { $status.Text = "Loading list... ${secs}s$after"; PS-Progress -1 "loading list · ${secs}s" }
    return
  }
  $warmWatch.Stop(); $finished = $script:warmProc.HasExited; $script:prepping = $false
  $sp = Get-PlaySplash; if ($sp) { $sp.SkipText = '' }
  if (!$finished) { Stop-WarmTree; throw 'Preparation timed out.' }
  if ($script:warmProc.ExitCode -ne 0) { throw "Preparation failed (exit $($script:warmProc.ExitCode))." }
  $script:warmedThisSession = $script:activeKey
  $bar.Style = 'Continuous'; $bar.Value = 1000
  $made = [regex]::Match((Read-Shared $script:warmLog), '(\d+) made in (\d+) s')
  $msg = if ($made.Success) { "$($made.Groups[1].Value) prepared in $($made.Groups[2].Value)s." } elseif ($script:toMake -eq 0) { 'Already up to date.' } else { "Finished in ${secs}s." }
  PS-Progress 1 ''; PS-Step $msg
  if ($script:warmThenPlay) { Open-Game } else { End-Prep; $bar.Visible = $false; Set-Status 'ok' 'Shaders ready' $msg }
} catch { $warmWatch.Stop(); $why = $_.Exception.Message; Write-Err "preparar" $_; $bar.Visible = $false
  if ($script:warmThenPlay) { PS-Finish; Restore-Form }
  End-Prep; Set-Status 'error' 'Shaders not ready' $why } })

$gameWin = New-Object Windows.Forms.Timer -Property @{ Interval = 500 }
$gameWin.Add_Tick({ try {
  $secs = ((Get-Date) - $script:gwStart).TotalSeconds
  $g = Get-Process victory -ErrorAction SilentlyContinue | ? { [FvWin]::Visible($_.MainWindowHandle) } | Select-Object -First 1
  if (-not $g) {
    if ($secs -gt 180 -or ($secs -gt 20 -and -not (Get-Process victory -ErrorAction SilentlyContinue))) { $gameWin.Stop(); PS-Finish }
    return
  }
  if (-not $script:gwFound) { $script:gwFound = Get-Date; PS-Step 'Game window ready'; PS-Finish }
  if ($optCtl['Zoom'].Index -ne 1) { $gameWin.Stop(); return }
  if (((Get-Date) - $script:gwFound).TotalSeconds -lt 3) { return }   # espera o jogo terminar de criar a janela
  $script:gwTries++
  if ([FvWin]::PressF11($g.MainWindowHandle)) { $gameWin.Stop(); Set-Status 'info' 'Game running' 'Sent F11 to the game.' }
  elseif ($script:gwTries -ge 8) { $gameWin.Stop(); Set-Status 'info' 'Game running' 'Press F11 in the game for full screen.' }
  } catch { $gameWin.Stop(); Write-Err 'janela do jogo' $_ } })

$watch = New-Object Windows.Forms.Timer -Property @{ Interval = 2000 }
$watch.Add_Tick({ try {
  $g = Get-Process victory -ErrorAction SilentlyContinue
  $mins = ((Get-Date) - $script:gameStart).TotalMinutes
  if ($g) { $script:gameSeen = $true; $m = ('Running for {0:0} min. This window returns on exit.' -f $mins); if ($stTitle.Text -ne 'Game running') { Set-Status 'info' 'Game running' $m } else { $status.Text = $m }; return }
  if (-not $script:gameSeen -and $mins -lt 1.5) { return }
  $watch.Stop(); $gameWin.Stop(); PS-Finish; $bPlay.Enabled = $true; $bPlay.Text = 'PLAY'
  if ($script:ownedMenu -and !$script:ownedMenu.HasExited) { $script:ownedMenu.Kill() }; $script:ownedMenu = $null
  Update-StoryControl; Read-Diag $script:gameLog; Show-Page 'Diagnostico'
  $kind = if ($script:lastReason -eq 'Game closed normally.') { 'info' } else { 'error' }
  Set-Status $kind 'Game closed' ('After {0:0.0} min. See Diagnostics.' -f $mins)
  $form.Opacity = 0; $form.WindowState = 'Normal'; $form.Activate(); [Media.SystemSounds]::Exclamation.Play()
  Invoke-Anim 'formfade' 220 { param($t) $form.Opacity = $t } $null
  if ($WatchTest) { "state=$($form.WindowState) status=$($stTitle.Text) | $($status.Text)" | Out-File (Join-Path $TestDir 'watch.txt') -Encoding utf8; $form.Close() }
  } catch { Write-Err 'vigia' $_ }
})

$form.Add_FormClosing({ try { $autoSave.Stop(); if ($script:autoReady -and (State-Sig (Get-State)) -ne $script:savedSig) { [void](Save-All -Auto) } } catch {} })
$form.Add_Shown({
  $script:savedSig = State-Sig (Get-State); $script:autoReady = $true; $autoSave.Start()
  Place-Pages; Fit-Nav; Show-Page $(if ($FirstRun) { 'Ez' } else { 'Perfis' })
  if ($TestDir) { return }
  if ($chapterCtl.Index -gt 0) { Set-Status 'info' $chapterCtl.Value.Text 'Change the campaign on the Game page.' }
  $form.Opacity = 0
  if ($bootSplash -and -not $bootSplash.IsDisposed) {
    $bootSplash.Step('Ready'); $bootSplash.SetProgress(1, ''); $bootSplash.Finish()
    $script:bootWait = New-Object Windows.Forms.Timer -Property @{ Interval = 40 }; $script:bootT0 = Get-Date
    $script:bootWait.Add_Tick({ if ($bootSplash.IsDisposed -or ((Get-Date) - $script:bootT0).TotalSeconds -gt 4) {
      $script:bootWait.Stop(); $form.Activate(); Invoke-Anim 'formfade' 220 { param($t) $form.Opacity = $t } $null } })
    $script:bootWait.Start()
  } else { Invoke-Anim 'formfade' 220 { param($t) $form.Opacity = $t } $null }
})

function Save-Shot($file) { $form.Refresh(); $bm = New-Object Drawing.Bitmap $form.Width,$form.Height; $form.DrawToBitmap($bm,(New-Object Drawing.Rectangle 0,0,$form.Width,$form.Height)); $bm.Save($file); $bm.Dispose() }
function Test-Cuts($tag) {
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
      Show-Page 'Ez'; for ($i = 0; $i -lt 5; $i++) { Show-EzStep $i; Save-Shot (Join-Path $TestDir "ez_$i.png") }
      $ezCtl['Zoom'].Btns[1].PerformClick(); $ezPresetBtns['Balanced'].PerformClick(); Show-EzStep 4; $ezRes = "resumo:`n$($ezSum.Text)"; $okEz = $true
      $ezRes += "`naplicado=$okEz Zoom=$($Opts | ? Key -eq 'Zoom' | % { $_.Vals[$optCtl['Zoom'].Index] }) Scale=$($Opts | ? Key -eq 'Scale' | % { $_.Vals[$optCtl['Scale'].Index] }) Lod=$(Get-SlideIdx $valCtl['lod'])"
      $form.Size = $form.MinimumSize; [Windows.Forms.Application]::DoEvents(); Fit-Nav
      foreach ($pg in 'Perfis','Tela','Distancia','Boost','Desempenho','Avancado') { Show-Page $pg; Save-Shot (Join-Path $TestDir "min_$pg.png") }
      $cuts += @(Test-Cuts 'minimo')
      $form.Size = Z 1600 960; [Windows.Forms.Application]::DoEvents()
      foreach ($pg in 'Boost','Perfis') { Show-Page $pg; Save-Shot (Join-Path $TestDir "big_$pg.png") }
      $cuts | Set-Content (Join-Path $TestDir 'cortes.txt') -Encoding utf8
      $c = $valCtl['lod']; Set-SlideIdx $c 3; $a = "lod idx=$(Get-SlideIdx $c) label=$($c.Label.Text)"
      $c.Label.PerformClick(); $a += " | depois de clicar no valor: idx=$(Get-SlideIdx $c) label=$($c.Label.Text)"
      $s = $optCtl['Scale']; $s.Btns[3].PerformClick(); $a += " | Scale=$($Opts | ? Key -eq 'Scale' | % { $_.Vals[$s.Index] }) campo='$($s.Value.Text)' aberto=$($s.Open)"
      $s.Btns[0].PerformClick()
      $a += "`n$ezRes"
      $cf = Join-Path $TestDir 'config.json'; $optCtl['Warm'].Btns[1].PerformClick()
      $sw = [Diagnostics.Stopwatch]::StartNew(); while ($sw.ElapsedMilliseconds -lt 1600) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 20 }
      $a += "`nauto: Warm no arquivo=$((Get-Content $cf -Raw | ConvertFrom-Json).Warm) status=$($stTitle.Text) | $($status.Text) backups=$(@(Get-ChildItem (Join-Path $TestDir 'backups') -Directory).Count)"
      $optCtl['Warm'].Btns[0].PerformClick()
      Show-Page 'Ez'; Show-EzStep 0; $ezCtl['Warm'].Btns[1].PerformClick()
      $sw = [Diagnostics.Stopwatch]::StartNew(); while ($sw.ElapsedMilliseconds -lt 1600) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 20 }
      $a += "`nez: Warm no arquivo=$((Get-Content $cf -Raw | ConvertFrom-Json).Warm) pagina Jogo=$($optCtl['Warm'].Value.Text)"
      $ezCtl['Warm'].Btns[0].PerformClick()
      Set-Seg $optCtl['Mnk'] 1; [void](Save-All -Auto); $a += "`nteclado desligado: VICTORY_MNK=$((Get-LaunchEnv)['VICTORY_MNK'])"; Set-Seg $optCtl['Mnk'] 0; [void](Save-All -Auto); $a += " | ligado: VICTORY_MNK=$((Get-LaunchEnv)['VICTORY_MNK'])"
      $sw = [Diagnostics.Stopwatch]::StartNew(); while ($sw.ElapsedMilliseconds -lt 1600) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 20 }
      $a += "`nauto2: Warm no arquivo=$((Get-Content $cf -Raw | ConvertFrom-Json).Warm) backups=$(@(Get-ChildItem (Join-Path $TestDir 'backups') -Directory).Count)"
      if ((Get-LaunchEnv)['VICTORY_FV_TEXTURE_REUSE'] -ne '1') {throw 'Stable runtime settings missing'}
      $a | Set-Content (Join-Path $TestDir 'controles.txt') -Encoding utf8
      try { $form.Size = Z 1200 780 } catch { "resize: $_`n$($_.ScriptStackTrace)" | Set-Content (Join-Path $TestDir 'erro.txt') }
    }
    try { $r = Save-All } catch { "$_`n$($_.ScriptStackTrace)" | Set-Content (Join-Path $TestDir 'erro.txt'); $form.Close(); return }
    (Get-LaunchEnv).GetEnumerator() | % { "$($_.Key)=$($_.Value)" } | Set-Content (Join-Path $TestDir 'env.txt')
    "saved=$r status=$($stTitle.Text) | $($status.Text)" | Out-File (Join-Path $TestDir 'result.txt') -Encoding utf8; $form.Close() })
} elseif ($Play) { $form.Add_Shown({ $bPlay.PerformClick() }) } elseif ($Prep) { $form.Add_Shown({ $bPrep.PerformClick() }) }
[void]$form.ShowDialog()