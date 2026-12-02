# Recomendações de Arquitetura — Tamagi OS (v1.7.2+)

Documento de consolidação técnica com a auditoria do estado atual da v1.7.2 (`origin/feat/v1.7-composefs-opencode-ux`) e o plano recomendado para evolução da base, CLI e integração nativa com o COSMIC.

---

## 1. Diagnóstico da Base Atual

A imagem base do Tamagi já é **100% `quay.io/fedora/fedora-bootc:45`**, sem depender mais de `ublue-os/base-main`. Ainda assim, o build mantém acoplamentos externos que devem ser geridos de forma explícita:

| Camada | Estado na v1.7.2 | Origem |
|---|---|---|
| **Base OCI** | `quay.io/fedora/fedora-bootc:45` | Fedora oficial |
| **Pacote `bootc`** | Atualizado via `updates-testing` (`build_files/05-latest.sh`) | Fedora `updates-testing` |
| **Kernel + kmods** | Kernel oficial do Fedora (`main`, Secure Boot nativo) + `v4l2loopback` compilado via RPM Fusion Free (`akmod-v4l2loopback`, sem `ublue-os/akmods`) | Fedora + RPM Fusion Free |
| **Codecs & Steam** | RPM Fusion Free (codecs) + Nonfree (`steam` + libs `i686` em DxAI), desabilitados em runtime | RPM Fusion |
| **Extras** | Tailscale (`pkgs.tailscale.com`, desabilitado em runtime), Flathub 100%, binários SHA-256 (`starship`, `btm`, `mise`, `Roboto Flex`) e compilação própria (`llama.cpp`, `cosmic-ext-classic-menu`, `welcome/`, `rust/`) | Fontes pinadas |
| **Rechunking OCI** | `rpm-ostree compose build-chunked-oci --bootc` (`rechunk.sh`) | Toolchain bootc/OSTree |

---

## 2. Decisão de Base: Fedora `bootc` vs. CentOS Stream `bootc` vs. openSUSE MicroOS

### Recomendação principal

**Manter `fedora-bootc` + `composefs` + entrega OCI assinada (`cosign`) para o `Tamagi-DxAI`.** Não migrar o `DxAI` para CentOS Stream `bootc` nem reescrever o sistema sobre openSUSE MicroOS.

### Comparativo técnico e para agentes de IA

| Critério | Fedora `bootc` (atual) | CentOS Stream `bootc` | openSUSE MicroOS |
|---|---|---|---|
| **Modelo atômico** | OCI + OSTree/`composefs` | OCI + OSTree/`composefs` | Snapshots Btrfs (`transactional-update`) |
| **Ciclo / estabilidade** | Semestral (maior rotatividade) | ~5 anos (ABI/API estável) | Rolling release testado (openQA) |
| **COSMIC + Gaming + Kernel novo** | Excelente (Fedora + `akmods`) | Fraco (exige empacotar COSMIC, Mesa e kernel) | Muito bom (Tumbleweed + OBS) |
| **Pacotes nativos sob demanda** | `systemd-sysext` (`tamagi-layer`) | `systemd-sysext` | `transactional-update` (nativo e robusto) |
| **Agentes de IA (determinismo)** | Bom, com algum churn entre versões Fedora | Excelente (drift mínimo, paridade servidor) | Muito bom + rollback Btrfs unificado OS/`/home` |
| **Entrega *bit-for-bit* assinada** | Sim (`ghcr.io` + `cosign` + `bootc switch`) | Sim (`ghcr.io` + `cosign` + `bootc switch`) | Não no modelo clássico (`zypper` por máquina) |
| **Melhor encaixe no Tamagi** | **`Tamagi-DxAI` atual** | **Futuro `SKL` / corporativo / headless** | Apenas se abandonar distribuição via imagem OCI |

### Diretrizes por edição

1. **`Tamagi-DxAI`:** permanecer em `fedora-bootc`. O ganho de entrega OCI reproduzível entre edições, assinatura `cosign` de imagem inteira, COSMIC nativo e stack Vulkan/gaming/`sched_ext` supera o custo de acompanhar o ciclo do Fedora.
2. **`Tamagi-SKL` / fork `SKL`:** manter no mesmo `Containerfile` enquanto o COSMIC não tiver empacotamento oficial sustentável no CentOS Stream. Reavaliar `centos-bootc` apenas se o foco escolar/corporativo demandar ciclo de 5 anos sem gaming nem kernel OGC.
3. **MicroOS:** descartado como migração enquanto a entrega por imagem OCI (`bootc`) for pilar do produto.

---

## 3. Hardening da Base e Limpeza de Supply Chain

1. **Remover dependência de `updates-testing` para `bootc`:** em `build_files/05-latest.sh`, voltar ao repositório `updates` estável assim que a versão necessária de `bootc` estiver promovida, evitando acoplar a estabilidade de boot a pacotes de teste.
2. **Formalizar a política de `ublue-os/akmods`:**
   - **Caminho pragmático (recomendado hoje):** manter `ghcr.io/ublue-os/akmods` como dependência explícita e documentada para o kernel OGC + `v4l2loopback`.
   - **Caminho de independência total (futuro):** só compilar/assinar o kernel OGC e kmods em pipeline próprio se o projeto exigir chave MOK própria e zero dependência de artefatos do Universal Blue.
3. **Migrar metadado legado:** trocar `/usr/share/ublue-os/image-info.json` por `/usr/share/tamagi/image-info.json` em `build_files/50-branding.sh` e `tests/image.sh` *(aguarda aprovação do dono)*.

---

## 4. Consolidação da CLI `tamagi`

A unificação em 5 comandos de topo (`update`, `pkg`, `ai`, `dev`, `sys`) já foi concluída (`tamagi-install`, `tamagi-remove`, `tamagi-ai` e `tamagi-agent` já saíram de `/usr/bin/`).

### Pendência recomendada *(aguarda aprovação do dono)*

- **Mover os 34 scripts `tamagi-*` de `system_files/usr/bin/` para `system_files/usr/libexec/tamagi/`** (seguindo o padrão já adotado por `/usr/libexec/tamagi/ai` e `/usr/libexec/tamagi/tamagi-boot`).
- Atualizar `exec_helper` em `rust/tamagi/src/main.rs`, unidades systemd, `.desktop` e `tests/image.sh`.
- **Benefício:** `$PATH` limpo, autocomplete do shell sem 34 comandos duplicados e superfície pública verdadeiramente unificada em `tamagi`.

---

## 5. Substituir `tamagi-menu` (GTK4/Python) pelo `cosmic-launcher` + Applet COSMIC

Hoje o desktop mantém **3 menus simultâneos** (`cosmic-ext-classic-menu`, `cosmic-launcher` residente e `tamagi-menu --service` residente em Python/GTK4). O `tamagi-menu` tem 945 linhas de Python + GTK4 + libadwaita, consome ~50–70 MB de RAM ociosa desde o login e exige `pkill`/`setsid` em `tamagi-lang` além de exceção de tiling.

O ativo central é `/usr/share/tamagi/actions.toml` (também consumido por `tamagi ai ask`), que deve ser **mantido intacto**.

### Fase 1 — Plugin nativo do `pop-launcher` em Rust (alto ROI)

- Criar um binário Rust estático pequeno (`rust/tamagi-launcher-plugin/`, ~150–200 linhas) compilado no estágio `tamagitools` do `Containerfile`.
- Instalar em `/usr/lib/pop-launcher/plugins/tamagi/` com `plugin.ron` (ex.: prefixo `t ` ou busca integrada) falando JSON-lines via `stdin`/`stdout` com o `cosmic-launcher`.
- Ler diretamente `/usr/share/tamagi/actions.toml` e as traduções `pt/en/es/fr`.
- Ações destrutivas usam confirmação no `foot` popup (`gum confirm`), eliminando o diálogo embutido em GTK4.
- Validado no uso real: remover `system_files/usr/bin/tamagi-menu`, `tamagi-menu-service.desktop`, `org.tamagi.Menu.desktop` e o reload de daemon em `tamagi-lang`.
- **Ganhos imediatos:** zero daemon extra em RAM (~50–70 MB livres), -945 linhas de UI Python/GTK4, visual 100% nativo COSMIC (tema Ipê, layer-shell Wayland, foco de teclado).

### Fase 2 — Applet nativo de painel em `libcosmic` (opcional, quando quiser status vivo na barra)

- Criar um único applet de painel COSMIC (`cosmic-ext-tamagi-applet`, em Rust/`libcosmic`, compilado no mesmo estágio `rustdesk` de `tamagi-welcome`) para:
  - Indicadores de status vivo (atualização pronta para reinício, IA local ativa, alerta de boot).
  - **Seletor de DNS em 2 cliques** (substituindo a GUI GTK4 de `system_files/usr/bin/tamagi-dns`).
  - Atalhos rápidos de sistema (energia, privacidade, tema).
- **Bônus arquitetural:** com `tamagi-menu` no `cosmic-launcher` e a GUI de `tamagi-dns` migrada para o applet `libcosmic`, torna-se possível **remover `gtk4` e `libadwaita`** (e reduzir o stack Python GUI) da imagem base, deixando o desktop **100% Rust + COSMIC nativo**.

*Nota:* o `cosmic-ext-classic-menu` (botão Iniciar na barra, `Super+Space`) é independente dessa migração e pode ser mantido para usuários que preferem o menu Iniciar clássico.

---

## 6. Checklist Priorizado de Execução

### Concluído na limpeza inicial (sem commit)
- [x] Atualizar cabeçalhos e docs de `ublue-os/base-main` para `fedora-bootc` (`Containerfile`, `skl/Containerfile`, `AGENTS.md`, `skl/README.md`, `README.md`).
- [x] Remover passos mortos herdados do Universal Blue (`ublue-os-just` em `build_files/10-packages.sh`, `luks-enable-tpm2-autounlock` em `build_files/90-finalize.sh`).
- [x] Corrigir comentários desatualizados (`build_files/packages.txt`, `rust/tamagi/src/main.rs`) e warning `unused_mut` em `rust/tamagi/src/pkg.rs`.

### Próximos passos (dependem de aprovação do dono)
1. [ ] Migrar `/usr/share/ublue-os/image-info.json` → `/usr/share/tamagi/image-info.json`.
2. [ ] Mover os 34 helpers `tamagi-*` de `/usr/bin/` para `/usr/libexec/tamagi/`.
3. [ ] Implementar Fase 1 do plugin `pop-launcher` em Rust (`rust/tamagi-launcher-plugin/`) e validar a remoção de `tamagi-menu`.
4. [ ] Avaliar Fase 2: applet de painel `libcosmic` absorvendo status vivo + seletor de DNS para eliminar `gtk4`/`libadwaita` da imagem.
5. [ ] Revisar remoção de `--enablerepo=updates-testing` para `bootc` em `build_files/05-latest.sh` quando a versão estável atingir paridade.
