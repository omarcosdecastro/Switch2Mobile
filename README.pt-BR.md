<!-- repokeel:translation lang=pt-BR source=README.md source-sha256=74e5af5f22278669922cda1cfab6122eb1871f9f27355f8c2cc34fb6b366cbc6 -->
![Marca Switch2Mobile com símbolo original e um controle portátil](assets/mobile/switch2mobile.jpg)

# Switch2Mobile

## [⬇ Baixar o APK para Android](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.4/Switch2Mobile-Android-arm64.apk)

**Android 13 ou superior · ARM64 · versão de teste com assinatura de debug**

Baixe o APK, toque em **Instalar** e abra o Switch2Mobile. O app cria suas pastas e abre **Jogos**. [Android 10–12](./docs/user/MobileInstall.mdx#android-10-to-12) · [iPhone e iPad](./docs/user/MobileInstall.mdx#iphone-and-ipad) · [QR code](./assets/mobile/android-download-qr.png) · [English](README.md)

Escolha um jogo no [catálogo de homebrew](./library/README.md) ou importe seu próprio arquivo. O Android usa Vulkan. No iOS, o app usa UIKit e permite acompanhar a execução pelo log no Simulator.

## Baixar jogos ou adicionar sua coleção

A Preview 4 oferece 20 jogos no Android, incluindo **Blockamok Remix**, **Snake (samjones246)** e **2048**. No Android, abra **Jogos → Homebrew** e busque um jogo. Selecione um título para ver seu tamanho, a fonte e a nota de compatibilidade. Toque em **Baixar** e abra o título salvo em **Jogos**. O app baixa apenas o título que você confirmar. No Android, o app também importa o NRO verificado dos ZIPs selecionados dos autores. No iOS, os downloads de NRO ficam em **Homebrew Library → Switch2Mobile catalog**.

Se você já usa uma versão anterior, escolha **Homebrew → Fontes do catálogo → Atualizar o catálogo atual**. [Jogos e resultados dos testes no Android](./library/README.md)

Você também pode importar um NRO local, colar o link HTTPS de um arquivo ou adicionar uma lista de jogos em JSON por arquivo ou URL. O catálogo incluído confere o SHA-256 de cada download. [Jogos, fontes e formato das listas](./library/README.md)

## Primeiro teste

**Já tem um arquivo?** Use **Jogos → Abrir arquivo** no Android ou **Open Homebrew** no iPhone e iPad. Você pode abrir um arquivo local grande onde ele está salvo. [Formatos e requisitos](./docs/user/MobileInstall.mdx)

**Quer testar antes?** Use **Homebrew → Executar teste de CPU offline** no Android ou **Run CPU Check** no iPhone e iPad. Para testar gráficos e controles no Android, escolha **2048** no catálogo.

| Plataforma | Estado |
| --- | --- |
| Android ARM64, versão 13 ou superior | O emulador Android 16 executou quatro casos da CPU com Vulkan SwiftShader e páginas de 16 KiB. |
| iOS Simulator em Apple silicon | Os quatro casos produziram os mesmos resultados. O renderizador nulo permite testar a CPU e consultar os logs. |
| iPhone e iPad, iOS 17 ou superior | O build ARM64 inclui MoltenVK. A instalação requer assinatura de desenvolvimento. A execução depende de permissão para memória executável. |

Os [resultados dos quatro casos](./docs/mobile-checks.json) incluem o hash de cada arquivo e os valores calculados pelo programa. A [lista de jogos](./library/README.md) mostra os testes de abertura no Xiaomi Pad 5. O desempenho em outros aparelhos e a compatibilidade com jogos comerciais variam.

| Catálogo no Android | Catálogo no iOS Simulator |
| --- | --- |
| ![Busca e seleção de jogos no catálogo do Switch2Mobile no Android](assets/mobile/android-library.png) | ![Lista de homebrew e notas de compatibilidade no iOS](assets/mobile/ios-library.png) |

## Controles e efeitos

No Android, abra **Post-Processing Effects** para combinar efeitos e salvar um preset. Com um homebrew que desenha na tela, experimente **CRT**, **Scanlines** ou **CelShading**. O emulador Android compilou os 23 efeitos incluídos.

No iOS, o primeiro controle SDL disponível assume o jogador um. O app preserva essa escolha enquanto o controle estiver conectado. Ao abrir outro app, o homebrew pausa. A execução continua quando você volta.

## Como o homebrew chega à tela

![Núcleo compartilhado com Vulkan no Android, MoltenVK no aparelho Apple e renderizador nulo no Simulator](assets/mobile/session.svg)

Em sistemas com páginas de 16 KiB, o núcleo usa Dynarmic e tabelas de páginas do sistema emulado. O identificador Android foi preservado. Uma atualização assinada com a mesma chave pode reutilizar os dados do app.

## Desenvolvimento

O guia de automação explica como verificar um APK e executar um teste reproduzível. Para relatar um problema, inclua aparelho, sistema, revisão do build, renderizador e passos para reproduzir. [Guia de automação](./docs/build/MobileAutomation.mdx) · [Instruções do repositório](./AGENTS.md) · [Licença](./LICENSE.txt)

O [índice para agentes](./llms.txt) aponta os módulos Android, iOS e o carregador de homebrew. O [verificador offline](./tools/mobile/check_apk_alignment.py) confere o alinhamento das bibliotecas nativas do APK. Consulte as [regras de contribuição](./CONTRIBUTING.md) e a [política de IA](./docs/policies/AI.mdx) antes de enviar alterações.

Remova caminhos pessoais dos logs antes de compartilhá-los. Use o [formulário de problemas](https://github.com/omarcosdecastro/Switch2Mobile/issues/new/choose) para falhas de compatibilidade e o [canal privado](./SECURITY.md) para falhas de segurança.

## Créditos

Djihad Mahboubi iniciou o Eglantine, derivado de Eden, Yuzu e Sudachi. O Switch2Mobile é um fork independente, sem vínculo com a Nintendo. [Projeto original](https://github.com/Eglantine-Community/Eglantine) · [Licenças de terceiros](./LICENSES/)
