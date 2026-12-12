# Game Design Document (GDD) — v0.2

**Título Provisório:** *Saci: Travessuras no Vilarejo*\
**Gênero:** Furtividade (*Stealth*), Simulação de Rotina (*Immersive Sim Light*) & Travessura Folclórica\
**Perspectiva:** Híbrida (3ª Pessoa com oclusão arquitetônica / 1ª Pessoa livre)\
**Estrutura de Mundo:** Mapa Único Contínuo (Floresta + Esconderijo + Vilarejo)\
**Stack de Desenvolvimento:** Godot Engine 4.3+ (GDScript) & Blender 4.x (Ubuntu Linux)

---

## 1. Visão Geral & Premissa

O jogador assume o papel do **Saci-Pererê**, habitante de uma floresta vizinha a um vilarejo isolado. O objetivo central é **sabotar a rotina do vilarejo** — seja por travessuras pontuais ou para impedir que o avanço sobre a mata revele sua caverna-esconderijo — utilizando furtividade, leitura de rotinas, manipulação sonora e o furto estratégico de objetos importantes.

---

## 2. Pilares de Design

1. **Um Item por Vez (Risco de Ida e Volta):** O Saci carrega apenas **1 objeto por incursão**, transformando cada roubo em uma operação completa de infiltração e extração até a caverna.
2. **Ciclo Dinâmico de Dia e Noite:**
   * **Dia:** Itens mais expostos ao ar livre, bancas e lojas abertas, porém moradores acordados, ativos e atentos.
   * **Noite:** Moradores recolhidos ou dormindo, lojas fechadas, porém portas fechadas, ambientes escuros e risco sonoro ao invadir casas.
3. **Sabotagem Direta vs. Indireta:** O jogador escolhe entre *sumir com itens* (impacto duradouro, mas maior risco de escalada policial) ou *sabotar rotinas sem roubar nada* (ex.: fazer barulho à noite para impedir que um morador durma e trabalhe no dia seguinte).
4. **Ecossistema Interdependente:** As rotinas dos moradores alimentam umas às outras (ex.: padaria consome lenha $\rightarrow$ queda no estoque $\rightarrow$ avanço do lenhador na mata $\rightarrow$ ameaça ao esconderijo).

---

## 3. Mundo, Câmera e Arquitetura

* **Mapa Único:** Transição contínua entre a caverna, a mata fechada, a borda da floresta e as ruas/casas/lojas do vilarejo, sem telas de carregamento.
* **Paisagem & Limites do Mapa:** O vilarejo fica numa clareira cercada de floresta por todos os lados, com um lago a sudoeste (não dá para entrar na água). Quanto mais perto do fim do mapa, mais fechada a mata, até virar uma barreira intransponível; ao longe, montanhas cobertas de floresta fecham o horizonte. Ninguém alcança a borda do mapa.
* **Sistema de Câmera & Visibilidade Interna:**
  * **3ª Pessoa (Padrão):** câmera próxima, logo atrás do Saci (cerca de 2,5 m), olhando levemente de cima (inclinação ajustável entre 10° e 60° para baixo).
    * *Exterior:* Telhados das construções e o topo da caverna são exibidos normalmente.
    * *Interior (Casas e Lojas):* Ao entrar, o telhado é ocultado e exibem-se **apenas as paredes Norte e Sul** (mantendo leitura espacial clara sem bloquear a visão).
    * *Interior (Caverna):* Ao entrar, o topo da caverna é removido para revelar o interior e os itens armazenados.
  * **1ª Pessoa:** Renderização arquitetônica completa e normal (paredes e tetos preservados), útil para inspeção, imersão e espiar ambientes.
* **Som Ambiente:** discreto. A mata soa só a pássaros de dia e só a grilos à noite, esparsos, sobre um vento bem baixo. O vilarejo não tem som ambiente próprio: ouve-se a mesma mata, mais baixa por estar longe. Moradores só conversam quando se encontram para conversar (praça, taverna); quem procura um item perdido resmunga de vez em quando; quem dorme ronca, mais alto no sono profundo. Esses sons são só ambientação: os moradores não os "ouvem".
* **Janelas e Portas:**
  * Janelas permitem observar o interior antes de entrar (posição dos moradores, estado de sono, localização de itens).
  * Portas precisam ser abertas manualmente e geram **propagação sonora**.

---

## 4. Sistemas Principais de Gameplay

### 4.1. Sistema de Som, Portas e Profundidade do Sono

* **Barulho de Abertura:** Forçar ou abrir uma porta emite som em um raio definido. A porta range ao abrir (mais baixo e devagar quando o Saci se esgueira), bate ao fechar e chacoalha a tranca quando forçada. Dentro das casas, só os moradores daquela casa ouvem a porta (as paredes abafam o som para os vizinhos); quem está na rua ouve normalmente.
* **Morador acordado pela porta:** quem acorda com a porta da própria casa se levanta, vai até a porta, olha em volta por alguns minutos e volta para a cama (o descanso perdido não volta). Se avistar o Saci, persegue-o.
* **Morador fecha a própria porta:** acordado, se vê aberta uma porta da própria casa, vai até ela e a fecha com calma (o som não alarma ninguém). Dormindo não percebe; perseguindo o Saci, procurando-o ou devolvendo um item, deixa para depois.
* **Raio Auditivo de Vigilância:** Se a porta estiver próxima a um posto de vigia (ex.: guarita), o guarda ouve até certa distância e entra em **Modo de Alerta**.
* **Profundidade do Sono:**
  * A profundidade do sono de cada NPC depende da **sua rotina** e de **há quanto tempo começou a dormir**.
  * **Sono Leve (início do descanso / horários irregulares):** O morador acorda ou fica alerta ao ouvir uma porta abrir.
  * **Sono Profundo (após longo período dormindo):** O morador não percebe a porta sendo aberta.
* **Sabotagem de Sono:** Fazer barulhos propositais perto de uma casa à noite impede o morador de descansar, reduzindo ou anulando sua produtividade no dia seguinte.
* **O Assobio do Saci:** O barulho proposital do Saci é o seu **assobio** (agudo, soprado, que sobe e desce). Ele se ouve a uns 10 m: acorda quem dorme leve, chama a atenção de quem está acordado e alerta a guarita. A benzedeira reconhece o assobio na noite como sinal do Saci.

### 4.2. Economia Ambiental: O Estoque de Lenha & Ameaça à Caverna

* O estoque de lenha fica **empilhado num telheiro encostado na casa do lenhador**. O HUD não mostra o nível: o jogador acompanha o suprimento olhando as pilhas (cheias, médias, baixas ou nenhuma).
* O lenhador **não vai à mata todos os dias**: ele avança apenas quando o estoque cai por consumo da vila (como o forno da padaria) ou por demandas específicas. Nesses dias ele leva o machado (que some da bancada) até a **entrada da mata** e derruba a próxima árvore da borda; as machadadas se ouvem de longe.
* **Consequência Narrativa/Espacial:** Se o lenhador avançar nas árvores próximas à borda da mata, ele expõe o caminho/cobertura da caverna do Saci.
* **Contramedidas do Jogador:**
  1. Roubar o machado e levá-lo à caverna (atrasa bastante, mas o ferreiro pode forjar outro e há risco de alerta maior).
  2. Fazer barulho à noite para tirar o sono do lenhador (atrasa o trabalho do dia seguinte sem gerar alerta de roubo).

### 4.3. Escalada de Segurança: Guardas da Capital

* Itens possuem **níveis distintos de relevância** para o vilarejo (ex.: frutas/objetos pessoais vs. ferramentas essenciais/itens comunitários).
* O sumiço de itens relevantes pode acionar o envio de **Guardas da Capital**, reforçando a vigilância e aumentando a dificuldade no vilarejo por um período temporário.
* **Alerta máximo (Guardas da Capital presentes):** um dos guardas vai à mata durante o dia (7h–18h) vasculhar à procura de itens escondidos, andando de um ponto a outro e parando para olhar; o que ele avista é devolvido ao dono. Ele não chega perto da caverna, e o que está guardado lá continua seguro. À noite ele volta para a vila. O outro guarda e o Vigia Tiago (nas rondas dele) mudam a rota e passam a rondar ao redor das casas, por trás e pelos lados.
* **Itens roubáveis (um por morador):**

  | Item | Dono | Onde fica | Relevância | Efeito do sumiço |
  | :--- | :--- | :--- | :---: | :--- |
  | Machado do lenhador | Seu Bento | Bancada da casa do lenhador | 7 | Sem corte de lenha; pede outro ao Mestre Otto. |
  | Martelo do ferreiro | Mestre Otto | Bancada da ferraria | 6 | A bigorna fica em silêncio (some o mascaramento de som) e Otto não forja nada até fazer outro martelo, mais devagar. |
  | Lanterna do vigia | Vigia Tiago | Guarita | 5 | Alarde na vila. |
  | Balança da quitanda | Seu Joaquim | Banca | 3 | Alarde na vila. |
  | Moringa de cachaça | Zé da Noite | Balcão da taverna | 3 | Alarde na vila. |
  | Caixote de frutas | Seu Joaquim | Estoque da quitanda | 2 | Alarde leve. |
  | Cesto de ervas | Dona Zulmira | Mesa da casa da benzedeira | 2 | Alarde leve. |
  | Cesto de ovos | Seu Tadeu | Mesa do sítio | 2 | Alarde leve. |
  | Pão | Dona Clara | Balcão da padaria | 1 | Travessura. |
  | Cesta de recados | Bia | Mesa da padaria | 1 | Travessura. |
  | Vara de pesca | Joselino | Suporte ao lado da barraca | 3 | Ninguém faz outra: ele anda pela vila procurando, irritado e resmungando, até alguém devolvê-la (ou ele mesmo achá-la). |

  O dono percebe o sumiço quando chega a um ponto da rotina no mesmo prédio do item. Só então (e não quando o Saci pega o item) a relevância alimenta a escalada de segurança, Bia fica sabendo e espalha o boato, e a Dona Zulmira pode ler o sinal. Na **Vigilância Aumentada** só enxerga mais longe quem foi avisado: quem percebeu o sumiço, quem conversou numa roda (praça/taverna) com alguém avisado, a própria Bia e os guardas. Quando a vila volta ao normal, os avisos se apagam.
* **Esconder em qualquer lugar:** o item carregado não precisa ir para a caverna: o Saci pode largá-lo onde estiver (atrás de uma casa, no mato, embaixo de uma árvore). Para o vilarejo ele continua sumido, e o Saci pode pegá-lo de novo depois sem contar como um novo roubo.
* **Devolução:** qualquer personagem (morador ou guarda) que avista um item largado (a uns 6 m de dia, 3 m à noite) vai buscá-lo e o leva na mão até o dono, onde quer que ele esteja, e o entrega na mão dele; o dono então leva o item de volta ao seu lugar (se estiver dormindo ou ocupado, o item volta direto ao lugar). O próprio dono que avista o seu item também o pega e o leva de volta ao seu lugar. Se quem carrega o item avistar o Saci no caminho, larga o item ali para persegui-lo. Os donos levam na mão as ferramentas que estão usando (ex.: o machado do lenhador).
* **Como cada item é segurado:** todos (moradores, guardas e o Saci) seguram cada item do jeito que ele é carregado de verdade. O caixote de frutas e a balança vão nas duas mãos, à frente da barriga, com os braços firmes por baixo. O machado, o martelo, a vara de pescar, a lanterna, os cestos e a moringa de cachaça vão numa mão só, pelo cabo ou pela alça. O pão vai na palma. O que se leva numa mão só fica na mão direita (a do arremesso, no Saci) e o braço segue balançando normalmente.
* **Marca sutil:** um pequeno brilho em forma de estrela pisca por um instante a cada poucos segundos sobre o item, e só aparece quando o Saci está a uns 7 m dele.

### 4.4. Fuga pela Mata

* **Fôlego dos perseguidores:** os moradores correm só por um tempo (uns 5 s); sem fôlego, param, curvam-se para a frente baixando a cabeça duas vezes para recuperar o ar e só então seguem o Saci andando até recuperar e então voltam a correr. Os guardas (Vigia Tiago e Guardas da Capital) aguentam correr bem mais (uns 12 s). A mata não os deixa mais lentos.
* **Quando perdem o Saci de vista:** um morador vai até onde o viu por último, olha em volta por pouco tempo e volta à rotina. Um guarda vasculha a área ao acaso (anda de um ponto a outro num raio de uns 10 m, parando para olhar) por cerca de 45 min de jogo antes de desistir.
* **À noite eles não entram na mata:** um morador que persegue o Saci ou ouve um barulho dentro da mata à noite para na borda, fica olhando para as árvores por um tempo e volta à rotina. Os guardas (Vigia Tiago e Guardas da Capital) entram só alguns metros antes de desistir.
* **Indicador de perseguição:** a roda de barulho do HUD fica âmbar enquanto alguém procura o Saci onde o viu por último e vermelha pulsante enquanto alguém o persegue.

### 4.5. Pedras para Distrair

* **Pedras pelo mundo:** as pedras não são infinitas. Há pedras soltas pela mata (na borda e no caminho da caverna) e do lado de fora das casas. O Saci pega uma com a tecla de interagir (E) e a leva na mão direita, a do arremesso, ocupando a mão como qualquer item: carregando outra coisa ele não pega pedra, e com a pedra na mão não pega outro item. Pedra não é roubo: ninguém sente falta, ninguém a devolve e ela não vai para o esconderijo da caverna. Largar (G) só a deixa no chão.
* **De novo à mão:** a pedra arremessada fica onde parou e pode ser pega de novo. Um lugar de onde o Saci tirou a pedra ganha outra depois de um dia, se não houver pedra ali perto.
* **Arremesso:** só com uma pedra na mão. Segurando o botão de arremesso aparece uma trajetória pontilhada e um anel no chão mostrando onde a pedra vai cair, na direção da câmera; quanto mais a câmera olha para o horizonte, mais longe (até uns 15 m). Ao soltar, ele arremessa. Entre um arremesso e outro há uns 3 s de espera.
* **Onde a pedra cai:** ela estala no chão e faz um barulho que se ouve a uns 14 m dali, não onde o Saci está.
* **Reação dos moradores:** quem está acordado e ouve vai direto até o local investigar, olha em volta por um tempo (uns 20 min de jogo) e, se não avistar o Saci, volta à rotina. Quem avista o Saci no caminho passa a persegui-lo. Quem dorme leve perto dali pode acordar.

---

## 5. Elenco, Lojas e Rotinas

| Personagem | Estabelecimento / Posto | Papel | Rotina Diurna | Sono & Vulnerabilidade | Papel na Sabotagem |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Seu Bento (Lenhador)** | Casa & Barraco do Lenhador | Extração de madeira | Checa o **estoque de lenha**; se baixo, vai à mata com o machado. | Deita cedo após dias de corte (**sono profundo na madrugada**); deita tarde em dias ociosos. | Alvo crítico para proteger a mata da caverna (roubo de machado ou privação de sono). |
| **Seu Joaquim (Vendedor de Frutas)** | Quitanda / Banca na Praça | Loja de frutas e mantimentos | Abre a quitanda/banca cedo; itens expostos sob vigilância constante até o fim da tarde. | Deita cedo (\~20h); atinge **sono profundo rápido**. | Alvo de travessuras leves, distrações e testes de furto diurno. |
| **Vigia Tiago (Guarda Local)** | Guarita | Vigilância e escuta | Ronda o vilarejo de dia; cochila brevemente à tarde. No fim da tarde, se a chuva apagou as tochas, reacende-as uma a uma. | Turno noturno na **guarita** até madrugada; ouve portas próximas e entra em **alerta**. | Define zonas de alto risco sonoro; só dorme tarde (sono leve até amanhecer). |
| **Dona Clara (Padeira)** | Padaria (Loja + Forno) | Produção de pães / consumo de lenha | Acorda antes do amanhecer (4h–5h), abre a padaria e consome **estoque de lenha**. | Deita muito cedo (\~19h); **sono profundo no meio da noite**. | Acelera a queda do estoque de lenha, pressionando o lenhador. |
| **Mestre Otto (Ferreiro)** | Ferraria / Oficina (Loja de Consertos) | Forja e manutenção | Trabalha na oficina (barulho de bigorna mascara sons próximos de dia). | Deita tarde (\~23h); **sono leve até o fim da madrugada**. | Pode repor ferramentas roubadas (como o machado do lenhador). |
| **Dona Zulmira (Benzedeira)** | Casa & Espaço de Ervas | Ervas, chás e observação | Fica na borda da mata colhendo ervas e atendendo relatos. | **Sono muito leve e irregular**. | Atende moradores com insônia e percebe sinais folclóricos dos sumiços. |
| **Seu Tadeu (Fazendeiro)** | Sítio / Casa do Fazendeiro | Abastecimento rural | Cuida do quintal/animais e leva cargas pontuais às lojas/vilarejo. | Deita cedo (\~20h30); **sono profundo na segunda metade da noite**. | Afeta abastecimento de insumos e gera movimento em área mais afastada. |
| **Bia (Ajudante / Moradora Ativa)** | Padaria / Centro | Apoio na loja e recados | Circula entre a padaria, lojas e praça durante o dia, notando sumiços. | Deita em horário intermediário (\~21h30); **sono leve no início da noite**. | Espalha comentários sobre sumiços e aumenta atenção na vila. |
| **Zé da Noite (Taverneiro)** | Taverna / Ponto Noturno | Funcionamento noturno | Descansa/organiza mais tarde; mantém atividade até tarde da noite. | Deita bem tarde (madrugada); **sono leve até o fim da manhã**. | Mantém movimento noturno e ocupa horários em que outros dormem pesado. |
| **Joselino (Pescador)** | Barraca à beira do lago | Pesca | Pesca no lago com a vara e o balde (o balde fica ao seu lado enquanto pesca); almoça na fogueira da barraca, passa pela praça e pela taverna. | **Não respeita o horário de dormir:** em alguns dias (sorteados) pesca a noite toda e dorme de dia na barraca; sono leve. | Testemunha noturna inesperada à beira do lago. Sem a vara, anda pela vila procurando, irritado, e não sai mais para pescar. |

---

## 6. Planejamento do que Deve Ter nas Construções (Mapa de Teste)

### 6.1. Caverna-Esconderijo (Na Mata)

* **Estrutura:** Uma montanha rochosa bem maior que a caverna, sem aparência de construção; a entrada estreita fica num paredão em recuo, ligada à mata. A câmara do Saci fica dentro da montanha: ao entrar em 3ª pessoa a montanha inteira (o "topo") é removida da visão, mantendo a sombra; paredes/rochas internas irregulares.
* **Conteúdo:** Área central/cantos para **depositar os itens levados** (1 por vez), espaço de repouso/fumaça do Saci, pontos de observação de saída.
* **Acabamento:** pedras assentadas em arco em volta da entrada, cipós pendurados no paredão, musgo, arbustos e arvoretas nas encostas, pedregulhos no pé da montanha. Dentro, paredes de rocha irregulares, estalactites e raízes no teto, uma laje de pedra para os itens, um ressalto com as coisas do Saci (gorro reserva, cachimbo, cabaça) e uma cama de palha sobre folhas. Colide por formas simples.
* **Fogueira:** no centro da câmara, cercada de pedras. Começa acesa; o Saci a apaga ou acende de novo com a tecla de interagir (E). É só ambientação (luz quente que tremula, chamas e estalos): ninguém a vê nem a ouve de fora, a chuva não a alcança e o vigia nunca vem acendê-la. Fica do jeito que o Saci deixou.

### 6.2. Estoque de Lenha (Telheiro do Lenhador)

* **Estrutura:** Telheiro aberto (deque de tábuas e cobertura de palha) encostado na parede leste da casa do lenhador, sem janela desse lado. Não há um depósito separado.
* **Conteúdo:** Três pilhas de lenha com **estados visuais claros** (cheio, médio, baixo/crítico, vazio) que o jogador acompanha ao longo dos dias.

### 6.3. Casa & Barraco do Lenhador (Seu Bento)

* **Estrutura:** Porta principal, janelas externas voltadas para passagem/pátio, área de dormir e área de trabalho.
* **Conteúdo:** Cama (com indicação visual/comportamental de sono), mesa/banco, suporte/bancada onde fica o **machado** (quando não está com ele ou na mata), o **telheiro com o estoque de lenha** (§6.2) e área propícia para **barulho noturno** (ex.: janelas, utensílios, portas).

### 6.4. Padaria da Dona Clara (Loja + Forno)

* **Estrutura:** Porta de acesso (frente da loja / lateral), janelas para ver o salão/forno por fora, separação entre área de atendimento e área de produção.
* **Conteúdo:** Balcão/exposição de pães (de dia), **forno a lenha** (consumidor do estoque de lenha), mesas/utensílios de padaria, e área de descanso/cama.

### 6.5. Quitanda / Banca do Seu Joaquim (Loja de Frutas)

* **Estrutura:** Banca/fachada aberta ou semiaberta na praça/rua comercial + cômodo/casa de apoio com porta e janela.
* **Conteúdo:** Caixotes/bancas de frutas expostas durante o dia, balança/cestos (itens leves para travessura), e cama/área de descanso noturno.

### 6.6. Guarita do Vigia Tiago

* **Estrutura:** Posto compacto com abertura ampla de visão/escuta para a rua/entrada e proximidade definida em relação a portas vizinhas.
* **Conteúdo:** Assento de vigia, ponto de apoio/lanterna, e **área de detecção sonora** para portas abertas dentro do raio definido.

### 6.7. Ferraria / Oficina do Mestre Otto (Loja de Consertos)

* **Estrutura:** Área de trabalho ruidosa (oficina) + espaço de moradia/descanso com porta e janela.
* **Conteúdo:** Bigorna, forja, bancada de ferramentas, matérias-primas/peças de reposição (base para forjar ferramentas substitutas), e cama de horário tardio.

### 6.8. Casa da Benzedeira (Dona Zulmira)

* **Estrutura:** Próxima à borda da mata, com porta, janela e espaço externo de ervas.
* **Conteúdo:** Bancada/prateleiras de ervas e chás, caldeirão/bules, e área de descanso de sono leve.

### 6.9. Sítio / Casa do Fazendeiro (Seu Tadeu)

* **Estrutura:** Casa mais afastada do centro com porta, janela e quintal/cercado externo.
* **Conteúdo:** Cama (sono profundo na segunda metade da noite), sacas/caixas de mantimentos, e área externa de animais/cargas.

### 6.10. Taverna do Zé da Noite (Estabelecimento Noturno)

* **Estrutura:** Salão de atendimento noturno + área de descanso com porta e janela.
* **Conteúdo:** Balcão/mesas, iluminação noturna (velas/lamparinas, tochas na entrada), e cama de dormir tarde.

### 6.11. Ruas, Tochas e Objetos do Vilarejo

* **Sem energia elétrica:** a iluminação das ruas vem de **tochas de fogo** em postes de madeira (rua principal, praça, estrada do sítio e entrada da taverna). Elas queimam ao entardecer e à noite e se apagam de dia; a guarita mantém um lampião a óleo.
* **Ruas de terra batida:** a rua principal, a praça, a estrada do sítio e a trilha do lenhador são de terra pisada, com contorno irregular que se esfuma na grama, sulcos de roda mais escuros na rua e na estrada do sítio, trilhas gastas de cada porta da frente até a rua e manchas de terra nua perto da praça. São só visuais: não mudam a navegação.
* **Clima — chuva rara:** a cada dia há uma chance mínima (~8 %) de uma pancada de chuva de 2 a 5 horas. Com chuva o céu fecha, a luz fica cinzenta e a neblina aumenta.
  * A chuva **apaga as tochas expostas** (mesmo de dia). Elas continuam apagadas — inclusive na noite seguinte — até o **Vigia Tiago** reacendê-las no fim da tarde (17h) de um dia sem chuva; se ainda chover nessa hora, ele faz a ronda normal e tenta de novo no dia seguinte.
  * **Vantagem furtiva leve:** enquanto chove, os ruídos do Saci são mascarados (−0,15 de intensidade percebida) e os NPCs enxergam 20 % menos longe. As noites sem tochas depois da chuva também são mais escuras.
* **Objetos de cenário:** barris, caixotes, sacas, fardos de feno, cocho d'água e carroças espalhados perto da taverna, quitanda, padaria/ferraria, lenhador e sítio. Têm acabamento artesanal (aduelas e aros de ferro nos barris, tábuas e travessas nos caixotes, rodas raiadas na carroça, tocha em poste lavrado com braseiro de ferro forjado), mas colidem por formas simples. São obstáculos sólidos (bloqueiam o Saci e os NPCs) e servem de cobertura visual, sem ocupar portas nem pontos de rotina.

### 6.12. Barraca do Pescador (Joselino)

* **Lugar:** na margem leste do lago, perto do vilarejo, com a frente aberta para a água.
* **Tem:** barraca de lona em A com colchonete dentro, caixote de tralhas, fogueira cercada de pedras na frente, o **suporte da vara de pesca** ao lado e o lugar do balde. Dois pontos de pesca na margem (norte e leste do lago).
* **Acabamento:** lona caída com bainha, costura e remendos, mastros amarrados, abas enroladas e presas, cordas até estacas, esteira de palha, colchonete com cobertor, caixote de tábuas com corda enrolada, rede com boias e lampião; fora, panela, tora para sentar e um varal de peixe secando. Colide por formas simples.
* **Uso:** de dentro, o Saci fica escondido pela lona (como dentro de uma casa); a vara no suporte é o item roubável de Joselino.

---

## 7. Roteiro Rápido do Teste

1. Verificar o **estoque de lenha** e observar as rotinas de dia (lojas abertas, itens mais expostos, moradores ativos) e noite (lojas fechadas, portas com som, sono variando por rotina/tempo dormido).
2. Testar a câmera em **3ª pessoa** (telhados fora, paredes Norte/Sul dentro, topo removido na caverna) e **1ª pessoa** (visão normal), além de espiar pelas **janelas** e abrir **portas** perto e longe da **guarita**.
3. Executar sabotagens: **tirar o sono à noite** (ex.: do lenhador) e **roubar 1 item por vez** até a caverna, observando o impacto na rotina, na lenha e na eventual vinda de **Guardas da Capital**.

---

## 8. Especificação Técnica & Arquitetura de Engenharia

### 8.1. Stack, Ambiente & Convenções de Projeto

* **Sistema Operacional:** Ubuntu Linux (automação via `Makefile` e scripts Python/Bash headless).
* **Engine:** **Godot Engine 4.3+ (GDScript estaticamente tipado)**.
  * **Renderer:** Forward+ (suporte nativo a iluminação dinâmica do ciclo dia/noite, sombras suaves e VoxelGI/SDFGI para interiores).
  * **Física:** Jolt Physics (ou GodotPhysics3D padrão com camadas estritamente segregadas).
* **Modelagem 3D & Pipeline:** **Blender 4.x** via execução headless (`blender --background --python <script>.py`) exportando diretamente em formato **glTF 2.0 (`.glb`)**.
* **Convenções de Nomenclatura (Godot / Linux case-sensitive):**
  * Pastas e arquivos: `snake_case` (ex.: `lenhador_house.tscn`, `sound_emitter.gd`).
  * Classes e Nós: `PascalCase` (ex.: `class_name SleepComponent`, `RoofNode`).
  * Sinais: `snake_case` no passado (ex.: `noise_emitted`, `item_stolen`, `firewood_changed`).

---

### 8.2. Estrutura de Diretórios do Projeto

```text
saci_sabotagem/
├── Makefile                    # Automação: build de assets Blender, testes headless, run
├── project.godot
├── GDD.md                      # Este documento de especificação
├── blender_scripts/            # Scripts Python para geração procedural de blocos/cenários
│   ├── generate_buildings.py   # Gera construções com camadas (Telhado, Paredes_NS, Paredes_LO)
│   └── generate_props.py       # Gera itens roubáveis, pilhas de lenha e mobiliário
├── assets/
│   ├── models/                 # Saída .glb gerada pelo Blender
│   ├── audio/
│   └── materials/
├── src/
│   ├── autoload/               # Singletons globais (EventBus, TimeManager, WorldState)
│   ├── player/                 # Controlador do Saci, câmeras (1ª/3ª pessoa) e inventário (1 slot)
│   ├── npcs/                   # Máquina de estados (FSM), rotinas, sono e percepção
│   ├── world/                  # Construções, portas, janelas, estoque de lenha, navegação
│   ├── systems/                # Propagação sonora, escalada de alerta, economia de lenha
│   └── ui/                     # Menu inicial (Novo Jogo, História do Saci), HUD minimalista, indicadores de som/sono/lenha
└── scenes/
    └── main_world.tscn         # Mapa único contínuo
```

---

Para atender à regra de câmera em **3ª pessoa** (ocultar telhado e paredes Leste/Oeste ao entrar em construções, mantendo Norte/Sul visíveis; e exibir tudo em **1ª pessoa**), todo modelo `.glb` de edificação gerado no Blender deve seguir esta hierarquia rígida de objetos/meshes:

1. **Unidades e Eixos:** Escala `1.0 = 1 metro`. Frente padrão voltada para `-Z` (Godot forward). Origem (`0,0,0`) no centro da base da construção.
2. **Nomenclatura Obrigatória de Malhas no Blender:**
   * `<nome>_roof` $\rightarrow$ Telhado / topo da caverna (ocultado em 3ª pessoa quando o jogador está dentro).
   * `<nome>_walls_ns` $\rightarrow$ Paredes Norte e Sul (permanecem visíveis em 3ª pessoa).
   * `<nome>_walls_ew` $\rightarrow$ Paredes Leste e Oeste (ocultadas em 3ª pessoa quando o jogador está dentro).
   * `<nome>_floor_interior` $\rightarrow$ Piso, mobiliário fixo, janelas e batentes (sempre visíveis).
   * `<nome>_col` $\rightarrow$ Sufixo padrão do Godot (`-col`) para geração automática de `StaticBody3D` / `CollisionShape3D` na importação.
     As casas colidem por volumes simples (caixas das paredes, piso e móveis; o prisma liso do telhado em `<nome>_roof_col`): beirais, telhas, caibros, cunhais e outros detalhes decorativos são só visuais. Detalhes das fachadas Leste/Oeste ficam em `_walls_ew`, os das Norte/Sul em `_walls_ns` e os do beiral em `_roof`.
     As folhas das portas usam `props/door_panel.glb` (tábuas verticais, travessas em Z, dobradiças de ferro, argola e tranca), escalado ao tamanho da folha e tingido com a `door_color` do prédio (`buildings.json`); a colisão continua uma caixa. Os móveis detalhados (camas, mesas torneadas, banquinhos, prateleiras, forno de barro, forja com coifa, caldeirão no tripé, balcão almofadado) colidem pelas formas simples que substituíram, sem mudar a navegação. As janelas têm moldura com cornija, peitoril interno e duas folhas de tábua e sarrafo abertas rentes à parede externa, na cor do acabamento; nada fica dentro do vão (espiar continua livre). Por fora, as casas ganham floreiras sob as janelas (flores abaixo do peitoril), bancos junto às frentes, barris de chuva sob os beirais e um varal no cercado do sítio, cada um colidindo por uma caixa simples, além de lampiões de parede e placas de ofício penduradas sem texto (pão, ferradura, caneca, folha), a partir de 2 m de altura e só visuais.
3. **Gatilho de Interior (`InteriorZone`):**
   * Cada construção possui uma `Area3D` cobrindo seu volume interno.
   * **Sinais:** `body_entered` / `body_exited` verificando o grupo `"player"`.
   * **Comportamento:** Alterna a propriedade `cast_shadow` para `SHADOW_CASTING_SETTING_SHADOWS_ONLY` nas malhas `_roof` e `_walls_ew` quando em 3ª pessoa (preservando as sombras no interior sem bloquear a câmera), e restaura para `ON` em 1ª pessoa ou ao sair.

---

### 8.4. Arquitetura de Sistemas Core (Godot)

#### A. Barramento de Eventos & Estado Global (`Autoloads`)

* **`TimeManager`:** Controla o relógio contínuo do jogo (ex.: `1 minuto real = 1 hora in-game`, configurável). Emite sinais `hour_changed(hour: int)` e `day_phase_changed(phase: DayPhase)` (`DAWN`, `DAY`, `DUSK`, `NIGHT`).
* **`WeatherManager`:** Clima (`CLEAR`, `RAIN`): sorteia a chuva rara de cada dia e emite `weather_changed(weather)` (ver §6.11).
* **`WorldState`:** Armazena o estado persistente do mundo:
  * `firewood_stock: int` (0 a 100; gatilho de corte do lenhador quando `< 40`).
  * `forest_edge_progress: float` (0.0 a 1.0; quanto mais próximo de 1.0, mais exposta fica a caverna).
  * `security_alert_level: int` (0 = Normal, 1 = Vigilância Aumentada, 2 = Guardas da Capital presentes).
  * `stolen_items: Array[StringName]` (itens depositados na caverna).
* **`EventBus`:** Desacopla comunicação entre som, NPCs e objetos (ex.: `noise_emitted(origin: Vector3, radius: float, intensity: float, source_type: StringName)`).

#### B. Sistema de Câmera Híbrida & Player (`SaciController`)

* **Movimentação:** `CharacterBody3D` com estados `IDLE`, `WALK`, `SNEAK` (reduz raio de ruído de passos), `JUMP` (pulo único característico) e `INTERACT`.
* **Inventário de 1 Slot (`CarryComponent`):**
  * Referência única `held_item: ItemData = null` anexada a um `Marker3D` no modelo do Saci.
  * Bloqueia coleta de novos itens enquanto `held_item != null`. Ao entrar na `CaveDropZone`, deposita o item e registra em `WorldState.stolen_items`.
* **Alternância de Câmera (`CameraRig`):**
  * Transição suave (`Tween` de 0.25s) entre `ThirdPersonCamera` (orbital próxima com `SpringArm3D`: 2,5 m, -30°, faixa de -60° a -10°) e `FirstPersonCamera` (na altura dos olhos do Saci, permitindo olhar através de `WindowArea` sem entrar na construção).

#### C. Sistema de Som, Portas & Profundidade do Sono

* **Portas (`InteractiveDoor`):**
  * Estados: `CLOSED`, `OPEN`, `LOCKED`.
  * Ao abrir, chama `EventBus.building_noise_emitted.emit(global_position, door_noise_radius, noise_intensity, &"door_open", building_id)`: dentro de prédios, só quem está no mesmo prédio ouve.
  * Abrir em modo `SNEAK` reduz `door_noise_radius` em 40% e aumenta o tempo de interação.
* **Propagação Sonora (`SoundSystem`):**
  * Calcula distância euclidiana entre `origin` e todos os nós no grupo `"sound_listeners"`.
  * **Mascaramento:** Se houver um emissor contínuo ativo no raio (ex.: bigorna do Mestre Otto de dia), subtrai o valor de atenuação antes de notificar os ouvintes.
* **Componente de Sono (`SleepComponent` acoplado aos NPCs):**
  * Calcula `sleep_depth: float` (0.0 = acordado, 0.1–0.4 = sono leve, 0.5–1.0 = sono profundo) com base em:

    $$
    \text{sleep\_depth} = \text{clamp}\left(\frac{\text{tempo\_dormindo}}{\text{tempo\_para\_sono\_profundo\_npc}} \times \text{fator\_cansaco}, 0.0, 1.0\right)
    $$
  * **Reação a Ruído:** Se `noise_perceived > (1.0 - sleep_depth)`, o NPC acorda/entra em alerta e recebe penalidade na variável `rest_quality: float`.
  * Se `rest_quality < 0.5` ao amanhecer, a rotina diurna do NPC sofre atraso ou falha (ex.: Seu Bento não vai cortar lenha).

#### D. Inteligência Artificial & Rotinas (`NPCBrain`)

* **Navegação:** `NavigationServer3D` com `NavigationRegion3D` único cobrindo estradas, interiores (atravessando portas) e trilhas da mata.
* **Agenda de Rotina (`RoutineResource`):** Recurso `.tres` por NPC contendo blocos horários (`start_hour`, `target_marker`, `action_state`, `required_item_id`).
  * *Exemplo (Seu Bento):* Às `07:00`, verifica `WorldState.firewood_stock < 40` e se possui `&"lumberjack_axe"`. Se verdadeiro, navega até a próxima árvore em pé da borda da mata (`ForestEdge`; `ForestCutMarker` como reserva) e aumenta `forest_edge_progress`; se o machado foi roubado, muda para estado `SEARCH_ITEM` e visita a Ferraria do Mestre Otto.

---

### 8.5. Camadas de Física & Colisão (Collision Layers)

| Camada | Nome | Uso |
| :--- | :--- | :--- |
| **1** | `world_static` | Terreno, paredes, pisos, móveis sólidos |
| **2** | `player` | Corpo físico do Saci |
| **3** | `npcs` | Moradores e Guardas |
| **4** | `interactables` | Portas, janelas, itens roubáveis, pontos de barulho |
| **5** | `triggers` | `InteriorZone`, `CaveDropZone`, `GuardHearingZone` |

---

### 8.6. Instruções de Execução para o Agente Gerador

1. **Passo 1 (Assets Modulares):** Gerar script Python para o Blender criar as 10 construções do mapa de teste em escala real (`whitebox` colorido por material) respeitando os sufixos `_roof`, `_walls_ns`, `_walls_ew` e `-col`, exportando para `assets/models/`.
2. **Passo 2 (Singletons & Dados):** Implementar `TimeManager`, `WorldState`, `EventBus` e os `Resources` de `ItemData` (com peso de relevância para escalada policial) e `RoutineResource` para os 10 NPCs.
3. **Passo 3 (Cena Principal & Navegação):** Montar `main_world.tscn` conectando Caverna $\leftrightarrow$ Floresta $\leftrightarrow$ Vilarejo, assar a `NavigationMesh` (`bake_navigation_mesh`) e posicionar os `Marker3D` de rotina.
4. **Passo 4 (Loops de Gameplay):** Implementar `SaciController` (câmera híbrida + 1 item), `InteractiveDoor` + `SleepComponent` + `SoundSystem`, e o ciclo de consumo/reposição de lenha.
5. **Passo 5 (Validação Headless):** Incluir target `make test` no `Makefile` rodando `godot --headless` para validar ausência de erros de parse, importação dos `.glb` e transição de estados de rotina/sono.