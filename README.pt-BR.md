<!-- repokeel:translation lang=pt-BR source=README.md source-sha256=2225e8fd36ffaf72ce03b90949ccbef331cb4f25d99c056647300725170de026 -->
# Switch2Mobile

Jogue homebrews de Switch no Android. Escolha entre [20 jogos](./library/README.md) ou abra seu próprio arquivo.

## ⬇ Baixar a Preview 5

| Seu aparelho | Instale um único APK |
| --- | --- |
| **Android 13 ou superior** | **[Baixar APK Android](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/Switch2Mobile-Android-arm64.apk)** |
| **Android 10 a 12** | **[Baixar APK Legacy](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/Switch2Mobile-Android-Legacy-arm64.apk)** |

Os dois APKs são versões de teste para ARM64 com assinatura de depuração. Se você já usa o Legacy, atualize com o APK Legacy para manter sua biblioteca, mesmo no Android 13 ou superior.

Abra o APK, toque em **Instalar** e inicie o Switch2Mobile. O app cria as pastas automaticamente.

[Guia de instalação](./docs/user/MobileInstall.mdx) · [Notas da versão](https://github.com/omarcosdecastro/Switch2Mobile/releases/tag/v0.1.0-preview.5) · [SHA-256](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/SHA256SUMS) · [iPhone e iPad](./docs/user/MobileInstall.mdx#iphone-and-ipad) · [English](README.md)

<details>
<summary>Escaneie um QR code para baixar no celular</summary>

| Android 13 ou superior | Android 10 a 12 ou quem já usa o Legacy |
| --- | --- |
| [![QR code do APK Android](assets/mobile/android-download-qr.png)](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/Switch2Mobile-Android-arm64.apk) | [![QR code do APK Legacy](assets/mobile/android-legacy-download-qr.png)](https://github.com/omarcosdecastro/Switch2Mobile/releases/download/v0.1.0-preview.5/Switch2Mobile-Android-Legacy-arm64.apk) |

</details>

![Marca Switch2Mobile com símbolo original e um controle portátil](assets/mobile/switch2mobile.jpg)

## Novidades da Preview 5

- **Jogue offline.** Abra **Jogos → Homebrew** e escolha um título marcado como **No aparelho**. Toque em **Jogar** para verificar o arquivo e iniciar o jogo.
- **Recupere um arquivo danificado.** Toque em **Baixar de novo**. O app verifica a nova cópia antes de substituir a anterior e mantém seu progresso.
- **Acompanhe a transferência.** A barra mostra o progresso quando o tamanho do arquivo é conhecido. Toque em **Cancelar** para descartar uma transferência incompleta.
- **Mantenha suas pastas.** Reconecte o armazenamento e atualize a lista em **Jogos**. O app lembra a pasta mesmo quando o dispositivo está desconectado.

**[🎮 Teste o exemplo](./examples/mobile-smoke/README.md)** · [Android](./docs/build/Android.mdx) · [iOS](./docs/build/iOS.mdx) · [Guia para agentes](./docs/build/MobileAutomation.mdx)

## Plataformas e limitações

| Plataforma | Testes registrados em diferentes versões |
| --- | --- |
| Android ARM64, versão 13 ou superior | O emulador Android 16 executou quatro casos da CPU com Vulkan SwiftShader e páginas de 16 KiB. |
| Android Legacy, ARM64, versão 10 ou superior | A versão de desenvolvimento da Preview 5 passou nos testes de catálogo, importação, arquivos e metadados em um emulador Android 13. |
| iOS Simulator em Apple silicon | Os quatro casos produziram os mesmos resultados. O renderizador nulo permite testar a CPU e consultar os logs. |
| iPhone e iPad, iOS 17 ou superior | O build ARM64 inclui MoltenVK. A instalação requer assinatura de desenvolvimento. A execução depende de permissão para memória executável. |

Os [resultados dos quatro casos](./docs/mobile-checks.json) incluem o hash de cada arquivo e os valores calculados pelo programa. A [lista de jogos](./library/README.md) mostra os testes de abertura no Xiaomi Pad 5. Ainda não há confirmação de desempenho em outros aparelhos ou de compatibilidade com jogos comerciais.

## Baixar jogos ou adicionar sua coleção

O catálogo do Android inclui **Blockamok Remix**, **Snake (samjones246)** e **2048**. Abra **Jogos → Homebrew** e busque um jogo. Selecione um título para ver seu tamanho, a fonte e a nota de compatibilidade. Toque em **Baixar** e abra o título salvo em **Jogos**. O app baixa apenas o título que você confirmar.

No Android, o app também importa o NRO verificado dos ZIPs selecionados dos autores. No iOS, os downloads de NRO ficam em **Homebrew Library → Switch2Mobile catalog**.

Se você já usa uma versão anterior, escolha **Homebrew → Fontes do catálogo → Atualizar o catálogo atual**. [Jogos e resultados dos testes no Android](./library/README.md)

Você também pode importar um NRO local, colar o link HTTPS de um arquivo ou adicionar uma lista de jogos em JSON por arquivo ou URL. O catálogo incluído confere o SHA-256 de cada download. [Jogos, fontes e formato das listas](./library/README.md)

## Primeiro teste

**Já tem um arquivo?** Use **Jogos → Abrir arquivo** no Android ou **Open Homebrew** no iPhone e iPad. Você pode abrir um arquivo local grande onde ele está salvo. [Formatos e requisitos](./docs/user/MobileInstall.mdx)

**Quer testar antes?** Use **Homebrew → Executar teste de CPU offline** no Android ou **Run CPU Check** no iPhone e iPad. Para testar gráficos e controles no Android, escolha **2048** no catálogo.

| Catálogo no Android | Catálogo no iOS Simulator |
| --- | --- |
| ![Busca e seleção de jogos no catálogo do Switch2Mobile no Android](assets/mobile/android-library.png) | ![Lista de homebrew e notas de compatibilidade no iOS](assets/mobile/ios-library.png) |

## Controles e efeitos

No Android, abra **Post-Processing Effects** para combinar efeitos e salvar um preset. Com um homebrew que desenha na tela, experimente **CRT**, **Scanlines** ou **CelShading**. O emulador Android compilou os 23 efeitos incluídos.

No iOS, o primeiro controle SDL disponível assume o jogador um. O app preserva essa escolha enquanto o controle estiver conectado. Ao abrir outro app, o homebrew pausa. A execução continua quando você volta.

## Como o homebrew chega à tela

![Núcleo compartilhado com Vulkan no Android, MoltenVK no aparelho Apple e renderizador nulo no Simulator](assets/mobile/session.svg)

Em sistemas com páginas de 16 KiB, o núcleo usa Dynarmic e tabelas de páginas do sistema emulado. O identificador Android foi preservado. Uma atualização assinada com a mesma chave pode reutilizar os dados do app.

## Para desenvolvedores e agentes de IA

Execute os testes locais das ferramentas com Python 3 na raiz do repositório.

```sh
python3 -I -m unittest discover -s tools/mobile -p 'test_*.py'
```

Consulte também os testes de recuperação da biblioteca no [Android](./docs/build/Android.mdx#test-library-recovery-on-android) e no [macOS](./docs/build/iOS.mdx#test-library-recovery-on-macos).

O guia de automação explica como verificar um APK e executar um teste reproduzível. Para relatar um problema, inclua aparelho, sistema, revisão do build, renderizador e passos para reproduzir. [Guia de automação](./docs/build/MobileAutomation.mdx) · [Instruções do repositório](./AGENTS.md) · [Licença](./LICENSE.txt)

O [índice para agentes](./llms.txt) aponta os módulos Android, iOS e o carregador de homebrew. O [verificador offline](./tools/mobile/check_apk_alignment.py) confere o alinhamento das bibliotecas nativas do APK. Consulte as [regras de contribuição](./CONTRIBUTING.md) e a [política de IA](./docs/policies/AI.mdx) antes de enviar alterações.

Remova caminhos pessoais dos logs antes de compartilhá-los. Use o [formulário de problemas](https://github.com/omarcosdecastro/Switch2Mobile/issues/new/choose) para falhas de compatibilidade e o [canal privado](./SECURITY.md) para falhas de segurança.

## Créditos

Djihad Mahboubi iniciou o Eglantine, derivado de Eden, Yuzu e Sudachi. O Switch2Mobile é um fork independente, sem vínculo com a Nintendo. [Projeto original](https://github.com/Eglantine-Community/Eglantine) · [Licenças de terceiros](./LICENSES/)
