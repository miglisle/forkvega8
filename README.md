# Fork Vega 8

Painel e launcher para a runtime **VIctory**, ajustado para **notebooks com iGPU AMD Vega** (memória compartilhada, UMA).
Testado num Ryzen 7 5825U com Vega 8 e 16 GB de RAM.

> **Não inclui arquivos do jogo.** Você precisa dos seus próprios arquivos do jogo (`game_scarlett_master.exe`).

## Capturas de tela

| | |
|---|---|
| ![Perfil](imagens/perfis.png) | ![Tela](imagens/tela.png) |
| ![Sombras](imagens/sombras.png) | ![Distância](imagens/distancia.png) |
| ![Boost](imagens/boost.png) | ![Diagnóstico](imagens/diagnostico.png) |

## Como usar

1. Baixe o `ForkVega8-vX.zip` em **[Releases](../../releases)** e extraia numa pasta.
2. Abra o **`ForkVega8.exe`**.
3. Na primeira vez, escolha o `game_scarlett_master.exe` do jogo.
4. Escolha as opções e clique em **JOGAR**.

Já vem tudo no zip: a runtime, o menu do Numpad 0 e o trainer do F4.

**O PC precisa ter:**
- [Microsoft Visual C++ Redistributable x64](https://aka.ms/vs/17/release/vc_redist.x64.exe) (a runtime usa)
- [.NET 8 Desktop Runtime x64](https://dotnet.microsoft.com/download/dotnet/8.0) (o menu Numpad 0 usa)

O Windows pode mostrar "O Windows protegeu o computador", porque o exe não tem assinatura digital. Clique em **Mais informações → Executar assim mesmo**. O código do exe está em `launcher/Launcher.cs`: ele só abre o `ForkVega8.ps1` que fica ao lado.

## Recursos

- Todas as opções gráficas em páginas: Tela, Efeitos, Distância, Mundo, Imagem, Jogo, Desempenho, Boost e Avançado
- Perfil **"Vega 8 estavel"**, feito para não estourar a memória da iGPU
- **Preparar shaders**: automático antes de jogar ou pelo botão **Preparar shaders**, com barra de progresso real (quantos já foram e a porcentagem)
- Página **Diagnóstico**: depois de cada sessão mostra FPS, ms, memória e por que o jogo fechou (falta de memória, device removed, crash do jogo)
- Backup automático das configurações antes de salvar
- Não altera nenhum arquivo do jogo

Os dados ficam em `%LOCALAPPDATA%\ForkVega8` (logs e cache de shaders). As opções ficam em `config.json`, ao lado do app.

## O que tem neste repositório

| Arquivo | O que é |
|---|---|
| `ForkVega8.ps1` | O app (PowerShell + WinForms). |
| `base_env.txt` | As variáveis `VICTORY_*` que o app passa para a runtime. |
| `launcher/` | Código do `ForkVega8.exe` e o `build.ps1` que monta o zip da release. |
| `patches/` | As mudanças na runtime e no menu. Junto com a base abaixo, é o código-fonte dos binários do zip. |
| `OTIMIZACAO.md` | O que foi medido: FPS, memória e o que não funcionou. |
| `NOTICES.txt` | Licenças dos componentes de terceiros que vão no zip. |

## Compilar a runtime e o menu

Base: [bymsec/victory-rx580](https://github.com/bymsec/victory-rx580), commit **`533901a`**.

```sh
git clone https://github.com/bymsec/victory-rx580
cd victory-rx580
git checkout 533901a
git apply ../ForkVega8/patches/*.patch
cargo build --release -p victory
dotnet build rx580/modmenu -c Release
```

| Patch | O que muda |
|---|---|
| `0001` | iGPU (UMA): orçamento de 85% da memória do sistema, guarda de exibição de texturas e tempo mínimo de 30 s antes de soltar texturas ociosas. |
| `0002` | HUD de FPS básico (`VICTORY_PANEL_STYLE=basic`), título simples da janela (`VICTORY_TITLE_SIMPLE=1`), linhas extras de diagnóstico e o nome e logo do Fork Vega 8 no HUD e na tela de preparar shaders. |
| `0003` | Menu do Numpad 0 mais quadrado, com cabeçalho pequeno, e pastas em `%LOCALAPPDATA%\ForkVega8`. |

Para montar o zip da release depois de compilar:

```powershell
powershell -ExecutionPolicy Bypass -File launcher\build.ps1 -Version 2.0
```

## Limites conhecidos

- Num Ryzen 7 5825U com 16 GB: **~3,5 FPS** nas cenas leves e quedas para ~1 FPS nas cenas pesadas.
- O Windows deixa a iGPU usar no máximo metade da RAM (~7,7 GB com 16 GB). Perto disso o jogo fica muito lento ou fecha por falta de memória. Mais RAM (24 GB ou mais) é o que mais ajuda.
- O gargalo restante é a CPU, que traduz os comandos do console a cada frame.

Detalhes em [OTIMIZACAO.md](OTIMIZACAO.md).

## Licença

GPL-3.0, a mesma da runtime VIctory. Veja `LICENSE` e `NOTICES.txt`.

## Versão

Versão atual: **2.0** (interface nova com animações, janela redimensionável, página Sombras e limite de memória de vídeo). Ainda é um projeto em teste: mande os erros que achar em **[Issues](../../issues)**. É assim que o app melhora.

## Issues

Antes de descrever o erro, coloque estas informações no começo da issue:

- **Placa de vídeo:** (ex.: Radeon Vega 8, RX 580, GTX 1650)
- **Processador:** (ex.: Ryzen 7 5825U)
- **RAM:** quanto tem no total (ex.: 16 GB) e se é notebook ou PC
- **Windows:** versão (ex.: Windows 10 22H2)
- **Perfil e opções:** qual perfil usou e o que mudou
- **O que aconteceu:** o que você fez e o que deu errado (crash, tela preta, FPS baixo...)
- **Diagnóstico:** um print da página **Diagnóstico** do app depois do erro

Se o jogo fechou, anexe também o `run.log` da pasta mais nova em `%LOCALAPPDATA%\ForkVega8\logs` (cole esse caminho na barra do Explorador).

Issue sem essas informações pode ser fechada, porque sem elas não dá para saber a causa.

um app feito so pra notebook fraco, notebook fraco ainda não fica por fora! :3
