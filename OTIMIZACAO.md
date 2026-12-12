# Fork Vega 8: diário de otimização (11/12/2026)

PC: Ryzen 7 5825U, Vega 8 (UMA), 16 GB de RAM.
O Windows deixa a iGPU usar no máximo **7706 MB** (budget do DXGI; 495 MB dedicados).
O jogo crasha ou trava (GPU 10–30× mais lenta) quando o uso chega a ~7,9 GB.

## Medições (mundo, parado depois de carregar o save, 1366x768, escala 0.5)
Os valores vêm do log da runtime, em médias de 5 s. "Pior 5 s" é a janela de 5 s mais lenta; não é um 1% low de verdade.

| Teste | FPS médio | ms/frame | Preparo CPU | Cópia de volta | GPU | Memória GPU | Resultado |
|---|---|---|---|---|---|---|---|
| Base, cena da praia (save antigo) | 3,54 | 285 | 226 | 118 | 21 | 7,4 GB | estável |
| Base, cena da cidade (save novo) | 0,9 | 1986 | 180 | 92 | 818 | 7,96 GB | no limite, GPU travando |
| E1: in place nível 2 + seções 4096 MB | – | – | – | – | – | – | sem memória no carregamento |
| E2: janelas REUSE + IDLE 20 s + CAP 1 GB | 0,3 | – | – | – | – | 7,9 GB | sem memória (1,3 GB de janelas presos por descritores) |
| E3: XMEM_COMMIT=0 (in place por partes) | 1,35 | 1300 | 466 | 115 | 461 | 7,95 GB | 10× mais janelas in place, mas ainda sem memória |
| Antigo: CARD_BUFFERS 512 MB (sessão 180344) | 4,8 | 210 | 106 | – | – | 7,96 GB | +40% de FPS, sem memória em ~3 min |

## Para onde vai a memória da GPU (VICTORY_VRAM_LEDGER=1, cena da cidade)
- Texturas do jogo (pool): ~1,56 GB. Render targets e "twins": ~1,1 GB.
- **Cópias da memória do jogo (janelas/buffers): 2,7–3,2 GB.** Duplicam o que já está na RAM e crescem com o tempo.
- mesh_emu_bank: 256 MB. Staging de texturas: 144 MB. List scratch: ~130 MB.
- Sem nome (driver, pipelines, heaps): ~1,5 GB.

## Onde vai o tempo de CPU (base, praia)
- A cada frame, ~350 MB de cópias de buffers são fotografados antes da GPU rodar e comparados depois ("looking through copies": ~92 ms).
- Sincronização dos descritores do jogo: ~97 ms por frame (44 ms esperando).
- Tradução das listas: 23.900 chamadas em ~890 ms somando todas as threads.
- A GPU fica parada esperando a CPU, a menos que a memória esteja no limite.

## Conclusões
1. O gargalo de FPS é a CPU, e a alavanca que funciona (CARD_BUFFERS maior) precisa de memória da GPU que não existe com 16 GB.
2. As opções que já existem na runtime para economizar memória (REUSE, IDLE, CAP, in place) não liberam o suficiente nessa cena.
3. A troca de save depois de aceitar os termos mudou a cena de teste. Os números de antes e depois disso não são comparáveis.

## Próximo trabalho no código (não feito ainda)

**Correção (depois de ler `shadow.rs`):** o caminho padrão já usa um lado só (buffer compartilhado). As "fotos" para comparar ficam na memória comum do processo (`Vec<u8>`, `give_back`), não na memória da GPU. Levar a comparação para a GPU exige uma cópia "before" **na memória da GPU** (~350 MB nessa cena). Isso aumenta justamente o recurso que já está no limite. A ideia de "2 cópias em vez de 3" abaixo não economiza memória da GPU em relação ao padrão. Também não há como aumentar o limite de 7706 MB: nem a BIOS nem o Adrenalin deste notebook têm a opção.

- **Cópias de buffer UMA de lado único:** numa iGPU, o "lado da CPU" (staging) e o "lado da GPU" de uma cópia de buffer podem ser a mesma memória (heap L0 write-back). Hoje o caminho de cópia na placa usa 3 cópias: staging + placa + before. Com 2, daria para ter a comparação feita pela GPU (o ganho de +40%) gastando a memória de hoje. Arquivos: `crates/victory-gpu/src/shadow.rs` (`card_for`, `Card`, `card_before`, `card_back`).
- Janelas presas por descritores: soltar a cópia quando o jogo reescreve o slot (já existe KEEP_SHOWN), e investigar por que 6.000 janelas ficam presas.
