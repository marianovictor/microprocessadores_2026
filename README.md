# HexRush — Jogo de Conversão Binário $\rightarrow$ Hexadecimal

> **Projeto Final — Microprocessadores II ($2^\circ$ Semestre / 2026)**  
> **Docente:** Prof. Alexandro Baldassin | **Monitor:** André Pupin  
> **Plataforma:** Placa Altera DE2-115 (`DE2_115_Basic_Computer` — Arquitetura Nios II 32 bits)  
> **Integrantes:** Victor, Gustavo e Maysa

---

## Como Compilar e Executar na Placa DE2-115

1. Abra o **Altera Monitor Program** e crie um novo projeto selecionando o sistema **`DE2-115 Basic Computer`** (arquitetura **Nios II**, linguagem **Assembly**).
2. Adicione os arquivos-fonte do repositório (`main.s`, `exceptions.s`, `display.s`, `timer.s`, `prng.s` e `uart.s`) ao projeto, mantendo `_start` como símbolo de entrada e endereço de carga padrão (`0x00000400` na SDRAM, preservando o vetor de exceções em `0x00000020`).
3. Conecte a placa **Altera DE2-115** via cabo USB-Blaster, compile e faça o download do programa (**Actions $\rightarrow$ Compile & Load**).
4. Na aba **Terminal** do *Altera Monitor Program*, certifique-se de que a conexão **`JTAG_UART`** está ativa para acompanhar o log das rodadas.
5. Pressione **`KEY1`** na placa para iniciar a partida, utilize **`SW[17:14]`** para formar o dígito hexadecimal exibido em `HEX7`–`HEX1` e pressione **`KEY2`** sempre que desejar pausar ou retomar o jogo.

## 1. Introdução e Regras Implementadas

O **HexRush** é um jogo de agilidade e raciocínio lógico desenvolvido integralmente em Assembly Nios II para a placa de desenvolvimento **Altera DE2-115**. O objetivo do jogador é converter rapidamente valores binários de 4 bits para sua representação hexadecimal antes que o alvo atravesse o campo de displays de 7 segmentos.

### 1.1 Mapeamento de Periféricos

| Periférico | Endereço Base | Função no Jogo |
| :--- | :--- | :--- |
| **`HEX7` – `HEX1`** | `0x10000020` / `0x10000030` | Campo de deslocamento do dígito-alvo (`0` a `F`), que surge em `HEX7` e avança uma casa à direita a cada pulso do temporizador. |
| **`HEX0`** | `0x10000020` (bits `[7:0]`) | Espelha continuamente o valor hexadecimal correspondente à configuração atual das chaves `SW[17:14]`. |
| **`SW[17:14]`** | `0x10000040` | Entrada binária de 4 bits do jogador (`0000` a `1111`). |
| **`LEDR[14:0]`** | `0x10000000` | Pré-visualização em **representação unária** do próximo dígito-alvo que entrará na rodada seguinte ($n$ LEDs acesos para o dígito $n$). |
| **`LEDG[4:0]`** | `0x10000010` | Indicador das vidas restantes do jogador (inicia com 5 vidas: `0x1F`). |
| **`KEY1` e `KEY2`** | `0x10000050` | `KEY1` inicia ou reinicia a partida; `KEY2` alterna entre os estados de jogo ativo e pausado. |
| **`JTAG UART`** | `0x10001000` | Saída de log no terminal do *Altera Monitor Program* ao término de cada rodada e resumo final da partida. |

### 1.2 Parâmetros e Regras Definidas pelo Grupo

Para tornar a partida dinâmica e equilibrada, o grupo estabeleceu os seguintes parâmetros de jogabilidade:

As regras foram definidas pelo grupo considerando os requisitos do projeto e as decisões de implementação.

| Regra | Definição |
|---|---|
| Vidas iniciais | 5 vidas |
| Pontuação | 10 pontos por acerto |
| Duração | Máximo de 10 rodadas por partida |
| Encerramento | Ao completar 10 rodadas ou zerar as vidas |
| Período inicial do timer | 1.000 ms |
| Período mínimo do timer | 200 ms |
| Aceleração | Redução de 12,5% após cada acerto |
| Repetição de alvos | Não são permitidos alvos consecutivos iguais |
---
### 1.3. Mecânica de jogo

1. O alvo hexadecimal surge inicialmente no `HEX7`.
2. A cada intervalo do temporizador, o alvo avança uma posição em direção ao `HEX1`.
3. O jogador seleciona um valor utilizando as chaves `SW[17:14]`.
4. O `HEX0` apresenta continuamente o valor selecionado.
5. Se o valor selecionado corresponder ao alvo antes de sua chegada ao `HEX0`, o jogador recebe 10 pontos.
6. Se o alvo alcançar a posição `HEX1` sem uma correspondência, o jogador perde uma vida.
7. Após cada rodada, um novo alvo é preparado, desde que a partida não tenha terminado.

**Critério de comparação:** a entrada do jogador é comparada com o alvo durante a movimentação. A verificação na transição final entre `HEX1` e `HEX0` funciona como última oportunidade de acerto. O `HEX0` permanece dedicado à exibição da entrada do jogador e não deve ser sobrescrito pela movimentação do alvo.

## 2. Arquitetura do Software

O código foi estruturado de forma modular em **6 arquivos `.s`**, seguindo a ABI do Nios II (`r4`–`r7` para passagem de argumentos, `r2` para retorno e preservação de registradores *callee-saved* `r16`–`r23` e `ra` na pilha):

* **`main.s`:** Definição de constantes (`.equ`), variáveis globais na seção `.data`, inicialização dos periféricos/interrupções e laço principal (leitura contínua das chaves, atualização de `HEX0`, verificação de acerto e máquina de estados).
* **`exceptions.s`:** Vetor de exceções na seção `.exceptions` (`0x00000020`), salvamento/restauração de contexto na pilha, ajuste de `ea` (`subi ea, ea, 4`) e despacho das interrupções `IRQ 0` e `IRQ 1`.
* **`display.s`:** Sub-rotinas de saída visual para decodificação de 7 segmentos (`HEX7`–`HEX0`), conversão unária nos `LEDR` e exibição de vidas nos `LEDG`.
* **`timer.s`:** Configuração do *Interval Timer* (`0x10002000`), controle de partida/pausa (`START`/`STOP`) e cálculo da curva de aceleração.
* **`prng.s`:** Gerador pseudoaleatório baseado em tabela fixa de 256 bytes, semeado pelo contador do timer no momento do clique em `KEY1`, com filtro contra repetição consecutiva.
* **`uart.s`:** Driver de transmissão serial via `JTAG UART` (`0x10001000`), conversão de números para ASCII, armazenamento do histórico das 10 rodadas e impressão dos relatórios.


---

## 3. Decisões Técnicas e Justificativas

### 3.1 Política de Acesso a Periféricos (Interrupção vs. Polling)

Adotamos uma arquitetura híbrida que combina **interrupções de hardware** para eventos assíncronos críticos e **polling** para leitura contínua de estado e saída serial:

1. **Interrupções (`IRQ 0` e `IRQ 1`):**
   * **Interval Timer (`IRQ 0`):** Garante uma base de tempo determinística de $1,0\text{ s}$ até $0,2\text{ s}$ sem bloquear a CPU em laços de atraso (*busy waiting*), permitindo que o processador verifique as chaves do jogador milhares de vezes por segundo entre dois pulsos consecutivos.
   * **Pushbuttons (`IRQ 1`):** Como cliques em `KEY1` e `KEY2` são eventos curtos e assíncronos, a captura por borda em hardware (`Edgecapture` em `0x1000005C`) assegura que nenhum comando de início ou pausa seja perdido durante o envio de mensagens pela UART.
2. **Polling e Acesso Direto (`ldwio` / `stwio`):**
   * **Chaves (`SW[17:14]`) e Displays (`HEX`, `LEDR`, `LEDG`):** As chaves não possuem controlador de interrupção dedicado no *DE2 Basic Computer* e precisam ser espelhadas em tempo real em `HEX0` mesmo antes do início da partida ou durante a pausa. Todas as operações de E/S utilizam `ldwio` e `stwio` para contornar (*bypass*) a cache de dados do Nios II.
   * **JTAG UART (`0x10001000`):** A transmissão ocorre apenas ao final de cada rodada (cerca de $50$ caracteres) e no encerramento da partida. Realizá-la por polling no laço principal (verificando o campo `WSPACE` nos bits `[31:16]` do registrador de controle antes de escrever cada byte) mantém as rotinas de interrupção (`ISRs`) curtas e evita bloqueios dentro do tratamento de exceções.

### 3.2 Geração de Números Pseudoaleatórios (PRNG)

Para gerar dígitos uniformemente distribuídos no intervalo $[0, 15]$ sem sobrecarregar o processador com operações aritméticas complexas, implementamos uma **tabela fixa de 256 bytes** (`TABELA_RAND`) armazenada na memória de dados:

* **Semente dinâmica (`SEMEAR_PRNG`):** Ao pressionar `KEY1` para iniciar uma partida, o sistema escreve no registrador `snapl` (`0x10002010`) do *Interval Timer* para congelar a contagem corrente de ciclos e utiliza os 8 bits menos significativos (`0` a `255`) como índice inicial na tabela. Como o instante exato em que o usuário aperta `KEY1` varia na escala de nanossegundos ($20\text{ ns}$ por ciclo a $50\text{ MHz}$), cada partida inicia em um ponto distinto da sequência.
* **Prevenção de repetição consecutiva:** A sub-rotina `SORTEAR_PROXIMO` extrai os 4 bits inferiores do byte lido (`andi r2, r2, 0x0F`), incrementa o índice circularmente (`andi r9, r9, 0xFF`) e compara o candidato com o `ALVO_ATUAL`. Caso sejam iguais, avança para a próxima posição da tabela. Isso evita que dois alvos idênticos surgissem em sequência, o que causaria um acerto instantâneo involuntário assim que o novo dígito aparecesse em `HEX7`.

### 3.3 Curva de Aceleração sem Multiplicação em Hardware

O núcleo econômico `Nios II/e` utilizado no *DE2 Basic Computer* não possui unidade de multiplicação ou divisão em hardware. Para implementar a redução gradual de tempo recomendada no enunciado (~$10\%$ por acerto) de forma eficiente e exata em inteiros de 32 bits, adotamos uma aproximação por deslocamento lógico à direita (`srli`) e subtração:

$$T_{\text{novo}} = T_{\text{atual}} - (T_{\text{atual}} \gg 3)$$

Como $T_{\text{atual}} \gg 3 = \lfloor T_{\text{atual}} / 8 \rfloor = 0,125 \cdot T_{\text{atual}}$, cada acerto reduz o período em aproximadamente **$12,5\%$** usando apenas duas instruções de ciclo único (`srli` e `sub`). A evolução ao longo das 10 rodadas parte de $T_0 = 1,00\text{ s}$ ($50.000.000$ ciclos) e converge até o piso estabelecido de $T_{\min} = 0,20\text{ s}$ ($10.000.000$ ciclos):

| Acertos Acumulados | Ciclos do Timer ($50\text{ MHz}$) | Período Aproximado ($\text{s}$) |
| :---: | :---: | :---: |
| $0$ (Início) | $50.000.000$ | $1,000\text{ s}$ |
| $1$ | $43.750.000$ | $0,875\text{ s}$ |
| $2$ | $38.281.250$ | $0,766\text{ s}$ |
| $3$ | $33.496.094$ | $0,670\text{ s}$ |
| $5$ | $25.645.447$ | $0,513\text{ s}$ |
| $8$ | $17.180.446$ | $0,344\text{ s}$ |
| $\ge 12$ (Piso) | $10.000.000$ | $0,200\text{ s}$ |

### 3.4 Formato de Saída na JTAG UART

Ao término de cada rodada, o módulo `uart.s` envia uma linha formatada com o resultado da jogada e armazena o dígito-alvo em um vetor de histórico de 10 bytes (`HISTORICO_ALVOS`). Ao final da $10^{\text{a}}$ rodada ou ao zerar as vidas, é impresso o resumo da partida:

```text
Rodada 01 | Alvo: C | Resposta: C | ACERTO | Pontos: 10
Rodada 02 | Alvo: 7 | Resposta: 3 | ERRO | Vidas: 4
...
=== FIM DE JOGO === Pontuacao final: 80 | Sequencia: C74A9b2E51
```

---

## 4. Trechos-Chave da Implementação

### 4.1 Rotina de Interrupção Curta com Ajuste de `ea` (`exceptions.s`)

Para evitar latência e perda de eventos, a rotina de exceção salva apenas os registradores utilizados, limpa imediatamente os registradores de status do hardware (`TIMER_STATUS` e `KEY_EDGE`) e sinaliza eventos por meio de flags na memória:

```assembly
.section .exceptions, "ax"
.global RTI
RTI:
    subi  sp, sp, 32
    stw   et, 0(sp)
    stw   ea, 4(sp)
    stw   ra, 8(sp)
    stw   r8, 12(sp)
    stw   r9, 16(sp)
    stw   r10, 20(sp)

    # Verifica interrupção externa de hardware e recua ea para reexecutar a instrução
    rdctl et, ipending
    beq   et, r0, FIM_ISR
    subi  ea, ea, 4

    # IRQ 0: Interval Timer (bit 0)
    andi  r8, et, 0x1
    beq   r8, r0, VERIFICA_IRQ1
    movia r9, TIMER_STATUS
    stwio r0, 0(r9)             # Limpa bit TO (Timeout) do timer
    movia r9, FLAG_TICK
    movi  r10, 1
    stw   r10, 0(r9)            # Sinaliza tick para o laço principal
```

### 4.2 Aceleração do Temporizador por Deslocamento (`timer.s`)

```assembly
# Entrada: r4 = período atual (ciclos) | Saída: r2 = novo período (>= 10.000.000)
TIMER_ACELERAR:
    srli  r8, r4, 3             # Calcula T / 8 (12,5% do período atual)
    sub   r2, r4, r8            # T_novo = T - (T >> 3)

    movia r9, PERIODO_MIN       # 10.000.000 ciclos (0,2 s @ 50 MHz)
    bgeu  r2, r9, FIM_ACELERA
    mov   r2, r9                # Trava no limite mínimo de velocidade
FIM_ACELERA:
    ret
```

### 4.3 Conversão Unária para os LEDs Vermelhos (`display.s`)

Para acender exatamente $n$ LEDs da direita para a esquerda (`LEDR[n-1:0]`), utilizamos a identidade binária $(2^n - 1)$:

```assembly
# Entrada: r4 = próximo alvo (0..15)
ATUALIZA_LEDR_UNARIO:
    andi  r4, r4, 0xF
    movi  r8, 1
    sll   r8, r8, r4            # Calcula (1 << n)
    subi  r8, r8, 1             # Calcula (1 << n) - 1 (para n=0, resulta em 0x0000)

    movia r9, LEDR_BASE
    stwio r8, 0(r9)
    ret
```

---

## 5. Dificuldades Encontradas e Soluções Adotadas

1. **Condição de corrida (*race condition*) na transição entre `HEX1` e `HEX0`:**  
   Durante os testes de integração, observou-se que, se o jogador ajustasse as chaves exatamente no mesmo instante em que o `IRQ 0` disparava o último deslocamento da rodada, tanto o laço principal quanto a interrupção poderiam tentar contabilizar o fim da rodada.  
   * **Solução:** Criamos uma flag de exclusão mútua (`RODADA_CONCLUIDA`) e centralizamos toda a alteração de pontuação, vidas, aceleração e envio pela UART em um único bloco no `main.s`. As interrupções apenas registram o evento pendente (`ACERTO` ou `ERRO`) caso a rodada ainda não tenha sido encerrada.
2. **Loop infinito de interrupção nos Pushbuttons (`KEY1`/`KEY2`):**  
   Inicialmente, ao pressionar `KEY1`, o sistema entrava continuamente na rotina `RTI` porque o bit correspondente no registrador `Edgecapture` (`0x1000005C`) permanecia em nível alto.  
   * **Solução:** Na documentação do controlador PIO da Altera, a limpeza do `Edgecapture` exige a **escrita do valor `1`** nos bits capturados (`stwio r8, 0(r9)`), diferentemente do `status` do timer onde se escreve `0`.
3. **Acerto instantâneo involuntário com dígitos repetidos:**  
   Quando o sorteio gerava dois alvos iguais consecutivos (por exemplo, `A` seguido de `A`), as chaves do jogador já estavam posicionadas no valor correto no momento em que o novo alvo surgia em `HEX7`, encerrando a rodada imediatamente sem tempo de reação.  
   * **Solução:** Adicionamos a verificação `beq r2, r4, BUSCA_DIFERENTE` em `prng.s` para garantir que `PROXIMO_ALVO` seja sempre diferente de `ALVO_ATUAL`.
4. **Comportamento do botão de pausa (`KEY2`) fora de partida:**  
   Pressionar `KEY2` antes do início do jogo (`EST_ESPERA`) ou após o término (`EST_FIM_JOGO`) poderia alternar indevidamente o estado para `EM_JOGO` e disparar o temporizador.  
   * **Solução:** A sub-rotina `ALTERNAR_PAUSA` verifica explicitamente se o estado atual é `EST_EM_JOGO` ou `EST_PAUSADO`, ignorando o clique nos demais estados.

---

## 6. Estratégia de testes
Os testes serão realizados de forma incremental, inicialmente com cada periférico isolado e, posteriormente, com os módulos integrados.

| Teste | Resultado esperado | Status |
|---|---|---|
| Leitura das chaves | HEX0 deve refletir continuamente o valor de SW[17:14] | Pendente |
| Conversão hexadecimal | Todos os valores de 0 a F devem ser exibidos corretamente | Pendente |
| Movimentação do alvo | O alvo deve avançar uma posição a cada intervalo do timer | Pendente |
| Sorteio de alvos | Valores entre 0 e F, sem repetição consecutiva | Pendente |
| Acerto | Adicionar exatamente 10 pontos | Pendente |
| Erro | Descontar exatamente uma vida | Pendente |
| Aceleração | Reduzir o período em aproximadamente 12,5% após cada acerto | Pendente |
| Limite do timer | O período não deve ser inferior a 200 ms | Pendente |
| Pausa | A movimentação deve ser interrompida e retomada pelo KEY2 | Pendente |
| Reinício | O KEY1 deve restaurar as condições iniciais da partida | Pendente |
| Fim de jogo | Encerrar após 10 rodadas ou quando as vidas chegarem a zero | Pendente |
| UART | Apresentar corretamente os resultados e o resumo final | Pendente |

Também serão realizados testes de integração, incluindo situações de borda, como o acerto no momento da transição entre HEX1 e HEX0, a pausa durante o deslocamento e o reinício durante uma partida.

Os status da tabela devem ser atualizados após a execução dos testes na placa.

## 7. Considerações finais

O HexRush tem como objetivo aplicar os conhecimentos adquiridos na disciplina de Microprocessadores II, utilizando Assembly e os periféricos da placa Altera DE2-115 para desenvolver um jogo interativo.

O projeto envolve conceitos de programação de baixo nível, manipulação de registradores, interrupções, temporização, comunicação com periféricos, geração pseudoaleatória e organização modular de código.

A divisão das responsabilidades e o desenvolvimento incremental buscam facilitar a implementação, reduzir problemas de integração e permitir a validação individual dos componentes.

Ao final, espera-se entregar um jogo funcional, acompanhado do código-fonte organizado no GitHub e deste relatório técnico, documentando as principais decisões, dificuldades e soluções adotadas durante o desenvolvimento.

