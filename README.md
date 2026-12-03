# Relatório Técnico de Projeto — HexRush (Assembly Nios II / DE2-115)

## 1. Introdução e Objetivo do Projeto

O **HexRush** é um jogo embarcado de reflexo e conversão binário-hexadecimal desenvolvido integralmente em **Assembly Nios II** para o kit de desenvolvimento **Altera/Intel DE2-115**. O sistema explora a programação de baixo nível sem sistema operacional (*bare-metal*), integrando periféricos mapeados em memória, controle de temporização em tempo real por hardware, tratamento de interrupções externas e comunicação serial via JTAG UART.

### Regras e Mecânica do Jogo
* **Objetivo:** Converter o dígito hexadecimal exibido nos displays de 7 segmentos para sua representação binária de 4 bits nas chaves deslizantes `SW[17:14]` antes que o caractere alcance o final da pista (`HEX1`).
* **Estrutura da Partida:** Cada partida é composta por até **10 rodadas**, iniciando com **5 vidas** (indicadas nos LEDs verdes `LEDG[4:0]`) e **0 pontos**.
* **Deslocamento e Pré-visualização:** A cada pulso do *Interval Timer*, o alvo atual desloca-se uma posição para a direita (`HEX7` $\rightarrow$ `HEX6` $\rightarrow \dots \rightarrow$ `HEX1`). Simultaneamente, o próximo dígito sorteado é exibido em código unário nos LEDs vermelhos (`LEDR`), enquanto `HEX0` espelha em tempo real o valor montado pelo jogador em `SW[17:14]`.
* **Pontuação e Progressão:**
  * **Acerto:** Reconhecido imediatamente quando `SW[17:14]` iguala o alvo atual. Soma **+10 pontos** (máximo de 100 pontos) e reduz o período do timer em **12,5%**, aumentando progressivamente a velocidade do jogo até o piso mínimo de `0,2 s`.
  * **Erro:** Ocorre se o dígito ultrapassar `HEX1` sem ser respondido. Subtrai **1 vida** e mantém a velocidade atual.
* **Controles Físicos:**
  * `KEY1`: Inicia uma nova partida ou reinicia o jogo a qualquer momento.
  * `KEY2`: Alterna entre pausa e retomada da partida (congelando o timer e a posição do display).
  * `SW[17:14]`: Entrada de 4 bits do jogador (`SW17` = MSB / peso 8, `SW14` = LSB / peso 1).

---

## 2. Arquitetura de Hardware e Mapa de Memória

O software interage diretamente com os controladores de I/O do sistema **DE2-115 Basic Computer** (clock base de **50 MHz**) utilizando instruções sem cache (`ldwio` e `stwio`) para garantir leitura e escrita imediatas no barramento Avalon:

| Periférico | Endereço Base (Hex) | Registradores / Offsets Utilizados | Função no Sistema |
| :--- | :---: | :--- | :--- |
| **Red LEDs (`LEDR`)** | `0x10000000` | `+0x0` (Data) | Exibe em código unário (`(1 << n) - 1`) o próximo dígito sorteado. |
| **Green LEDs (`LEDG`)** | `0x10000010` | `+0x0` (Data) | Exibe em barra unária as vidas restantes (`0x1F` = 5 vidas). |
| **7-Segment (`HEX3..0`)** | `0x10000020` | `+0x0` (Data) | `HEX0` exibe a entrada `SW[17:14]`; `HEX3..1` exibem o alvo nas posições 3 a 1. |
| **7-Segment (`HEX7..4`)** | `0x10000030` | `+0x0` (Data) | Exibe o alvo nas posições iniciais 7 a 4 (`HEX7` $\rightarrow$ `HEX4`). |
| **Slider Switches (`SW`)** | `0x10000040` | `+0x0` (Data) | Leitura contínua dos 4 bits superiores (`SW[17:14]`). |
| **Pushbuttons (`KEY`)** | `0x10000050` | `+0x8` (`KEY_MASK`), `+0xC` (`KEY_EDGE`) | Gera **IRQ 1** ao pressionar `KEY1` (`0x2`) ou `KEY2` (`0x4`). |
| **JTAG UART** | `0x10001000` | `+0x0` (`UART_DATA`), `+0x4` (`UART_CTRL`) | Envia logs de rodada e resumo final verificando espaço livre (`WSPACE`). |
| **Interval Timer** | `0x10002000` | `+0x0` (Status), `+0x4` (Control), `+0x8` (`periodl`), `+0xC` (`periodh`) | Gera **IRQ 0** periodicamente (`50.000.000` ciclos = `1,0 s` iniciais). |

---

## 3. Arquitetura de Software e Modularização

O código-fonte foi estruturado em **6 módulos independentes**, seguindo a convenção de chamadas (ABI) do Nios II (`r4..r7` para argumentos, `r2` para retorno, `r16..r23` preservados na pilha):

```text
hexrush/
├── exceptions.s   # Vetores .reset (0x00) e .exceptions (0x20) e rotina RTI (IRQ 0 e IRQ 1)
├── timer.s        # Driver do Interval Timer (configuração 32 bits, start, stop e aceleração)
├── prng.s         # Gerador pseudoaleatório de dígitos hexadecimais sem repetição consecutiva
├── display.s      # Decodificação 7 segmentos, multiplexação HEX7..0 e barras unárias LEDR/LEDG
├── uart.s         # Comunicação serial JTAG UART com polling de FIFO (WSPACE) e formatação ASCII
└── main.s         # Máquina de estados, laço principal, controle de rodadas, pontuação e vidas
```

### Detalhamento dos Módulos

1. **`exceptions.s` (Tratamento de Exceções e Interrupções):**
   * Posiciona o salto inicial para `_start` na seção `.reset` (`0x00000000`) e a rotina `RTI` na seção `.exceptions` (`0x00000020`).
   * Verifica `ipending` (`ctl4`), recua `ea` em 4 bytes (`subi ea, ea, 4`) para retomar a instrução interrompida via `eret`, limpa o pedido de interrupção no periférico (`TIMER_STATUS` ou `KEY_EDGE`) e sinaliza *flags* globais (`FLAG_TICK`, `FLAG_INICIO`, `FLAG_PAUSA`).
2. **`timer.s` (Temporização e Escalamento de Dificuldade):**
   * Divide períodos de 32 bits entre `periodl` e `periodh` (`TIMER_CONFIG`), controla os bits `ITO`, `CONT`, `START` e `STOP` (`TIMER_START` / `TIMER_STOP`) e implementa `TIMER_ACELERAR` utilizando deslocamento lógico (`srli r8, r4, 3` $\rightarrow$ $-12,5\%$) limitado a `PERIODO_MIN = 10000000` (`0,2 s` a 50 MHz).
3. **`prng.s` (Sorteio Pseudoaleatório):**
   * Utiliza o contador livre `CONTADOR_RAND` incrementado a cada iteração do laço principal (`andi r2, r4, 0xF`). Caso o dígito sorteado coincida com o alvo anterior, incrementa `+1` módulo 16 para impedir repetições consecutivas.
4. **`display.s` (Interface Visual):**
   * Converte valores `0..15` através da tabela `TABELA_7SEG` (`0` a `9`, `A`, `b`, `C`, `d`, `E`, `F`).
   * Posiciona o byte do alvo nos registradores `HEX3_0` ou `HEX7_4` por meio de deslocamentos múltiplos de 8 bits (`slli`), preservando o byte menos significativo (`HEX0`) para a leitura contínua de `SW[17:14]`.
5. **`uart.s` (Telemetria Serial):**
   * Implementa `UART_PUTC` com verificação do campo `WSPACE` (bits `[31:16]` de `UART_CTRL`) antes de cada escrita em `UART_DATA`, evitando perda de caracteres na FIFO.
   * Formata e transmite o relatório de cada rodada (`UART_LOG_RODADA`, recebendo o 5º argumento via pilha) e o encerramento da partida com a sequência completa dos dígitos sorteados (`UART_LOG_FIM`).
6. **`main.s` (Orquestração e Máquina de Estados):**
   * Gerencia os estados `EST_ESPERA (0)`, `EST_EM_JOGO (1)`, `EST_PAUSADO (2)` e `EST_FIM (3)`, combinando *polling* de alta frequência nas chaves `SW[17:14]` com o processamento síncrono das *flags* levantadas pelas interrupções.

---

## 4. Validação e Testes

A validação foi conduzida em duas etapas: testes unitários por módulo no simulador **CPUlator (Nios II DE2-115)** e validação integrada completa em hardware real no **Altera Monitor Program**.

### 4.1 Testes Unitários (CPUlator)
* **`display.s`:** Validado com entrada `SW = 9` (`HEX0 = 9`), alvo `C` na posição `5` (`HEX5 = C`), `LEDR` unário com 7 LEDs acesos (`0x7F`) e `LEDG` com 5 vidas (`0x1F`).
* **`prng.s` + `uart.s`:** Validado o sorteio sem repetição consecutiva (`contador = 12`, `anterior = 12` $\rightarrow$ saída `0x0D` / `'d'`) e a saída serial formatada na JTAG UART para cenários de acerto, erro e fim de jogo.
* **`exceptions.s`:** Validado o disparo periódico de **IRQ 0** (alternando `LEDG0`) e as interrupções externas de borda de **IRQ 1** em `KEY1` (`LEDG1`) e `KEY2` (`LEDG2`).
* **`timer.s`:** Validada a aceleração progressiva via `TIMER_ACELERAR` a cada pulso de `KEY1` e a suspensão/retomada exata da contagem via `TIMER_STOP` e `TIMER_START` em `KEY2`.

### 4.2 Teste de Integração Completa (Exemplo de Saída JTAG UART)

```text
Rodada 01 | Alvo: 9 | Resposta: 9 | ACERTO | Pontos: 10
Rodada 02 | Alvo: A | Resposta: A | ACERTO | Pontos: 20
Rodada 03 | Alvo: 6 | Resposta: 0 | ERRO | Vidas: 4
Rodada 04 | Alvo: 8 | Resposta: 8 | ACERTO | Pontos: 30
Rodada 05 | Alvo: F | Resposta: F | ACERTO | Pontos: 40
Rodada 06 | Alvo: 2 | Resposta: 2 | ACERTO | Pontos: 50
Rodada 07 | Alvo: d | Resposta: C | ERRO | Vidas: 3
Rodada 08 | Alvo: 3 | Resposta: 3 | ACERTO | Pontos: 60
Rodada 09 | Alvo: F | Resposta: 0 | ERRO | Vidas: 2
Rodada 10 | Alvo: 2 | Resposta: 2 | ACERTO | Pontos: 70
=== FIM DE JOGO === Pontuacao final: 70 | Sequencia: 9A68F2d3F2
```

---

## 5. Como Compilar e Executar na Placa DE2-115

1. Abra o **Altera Monitor Program** e crie um novo projeto (**File $\rightarrow$ New Project...**) selecionando a arquitetura **Nios II** e o sistema **DE2-115 Basic Computer**.
2. Em **Program Type**, selecione **Assembly Program** e adicione os 6 arquivos `.s` (`exceptions.s`, `timer.s`, `prng.s`, `display.s`, `uart.s`, `main.s`), definindo `_start` como símbolo inicial.
3. Em **System Settings**, configure *Host connection* para **USB-Blaster** e *Terminal device* para **JTAG_UART**.
4. Em **Memory Settings**, defina o *Start offset in device (hex)* das seções **`.text`** e **`.data`** como **`100`** (`0x100`), garantindo que não haja sobreposição com os vetores `.reset` (`0x0`) e `.exceptions` (`0x20`).
5. Baixe o hardware na placa (**Actions $\rightarrow$ Download System**), compile e carregue o código (**Actions $\rightarrow$ Compile & Load**) e inicie a execução (**Actions $\rightarrow$ Continue / F3**).
6. Pressione **`KEY1`** na placa DE2-115 para iniciar a partida e acompanhe os logs em tempo real na aba **Terminal**.
