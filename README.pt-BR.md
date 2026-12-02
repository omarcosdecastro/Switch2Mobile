<!-- repokeel:translation lang=pt-BR source=README.md source-sha256=6daee27f8589be8fb6f9476be3fdb6764f0de2d25c6a0df218930defb1124782 -->
![Marca Switch2Mobile com símbolo original e um controle portátil](assets/mobile/switch2mobile.jpg)

# Switch2Mobile

## [⬇ Baixar o APK para Android](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.1/Switch2Mobile-Android-arm64.apk)

**Android 13 ou superior · ARM64 · versão de teste com assinatura de debug**

Abra o APK no aparelho para instalar o Switch2Mobile. [QR code para o celular](./assets/mobile/android-download-qr.png) · [Notas da versão e SHA-256](https://github.com/omarcosdecastro/Switch2Mobile/releases/tag/v0.1.0-preview.1) · [English](README.md)

Escolha um jogo no [catálogo de homebrew](./library/README.md) ou importe seu próprio arquivo. O Android usa Vulkan. No iOS, o app usa UIKit e permite acompanhar a execução pelo log no Simulator.

## Baixar jogos ou adicionar sua coleção

No Android, abra **Jogos → Homebrew**. No iOS, abra **Homebrew Library → Switch2Mobile catalog**. O catálogo oferece **2048**, **Mice Breeder** e um teste de CPU. Selecione um título para consultar o publicador e a nota de compatibilidade. Confirme o download e abra a cópia salva para jogar.

Você também pode importar um NRO local, colar o link HTTPS de um arquivo ou adicionar uma lista de jogos em JSON por arquivo ou URL. O catálogo incluído confere o SHA-256 de cada download. [Jogos, fontes e formato das listas](./library/README.md)

## Primeiro teste

1. Instale o [APK Android](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.1/Switch2Mobile-Android-arm64.apk) ou compile o app iOS em um Mac com Apple silicon. [Android](./docs/build/Android.mdx) · [iOS](./docs/build/iOS.mdx)
2. Prepare o pequeno programa de teste do repositório. Ele aparece como **Switch2Mobile CPU Smoke** na biblioteca, escreve `SWITCH2MOBILE_GUEST_OK` no log e encerra. [Exemplo e resultado esperado](./examples/mobile-smoke/README.md)
3. No Android, coloque o arquivo `.nro` em uma pasta, conceda acesso pelo seletor do sistema e toque no título. No iOS, toque em **Open Homebrew** e selecione o arquivo em Arquivos.

| Plataforma | Estado |
| --- | --- |
| Android ARM64, versão 13 ou superior | O emulador Android 16 executou quatro casos da CPU com Vulkan SwiftShader e páginas de 16 KiB. |
| iOS Simulator em Apple silicon | Os quatro casos produziram os mesmos resultados. O renderizador nulo permite testar a CPU e consultar os logs. |
| iPhone e iPad, iOS 17 ou superior | O build ARM64 inclui MoltenVK. A instalação requer assinatura de desenvolvimento. A execução depende de permissão para memória executável. |

Os [resultados dos quatro casos](./docs/mobile-checks.json) incluem o hash de cada arquivo e os valores calculados pelo programa. A renderização em aparelho físico, o desempenho e a compatibilidade com jogos comerciais ainda precisam de testes. O importador do iOS aceita homebrew sem criptografia de até 256 MiB.

| Catálogo no Android | Catálogo no iOS Simulator |
| --- | --- |
| ![Catálogo do Switch2Mobile com 2048, Mice Breeder e teste de CPU](assets/mobile/android-library.png) | ![Lista de homebrew e notas de compatibilidade no iOS](assets/mobile/ios-library.png) |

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
