---
name: kinoite-audit-clean
description: >-
  Use this skill when auditing, cleaning, or validating the kinoite-bluebuild
  repository to detect invalid, broken, unused, or non-recommended settings
  and redundant workarounds already provided natively by upstream Fedora,
  bootc, or modern Linux kernels, always verifying against the live host
  and official web documentation.
---

# Kinoite BlueBuild Audit & Clean

Execute este fluxo em ordem sempre que auditar, limpar ou revisar configurações do projeto. Nunca proponha remover, alterar ou manter uma configuração apenas por intuição — exija evidência empírica do host e confirmação em documentação oficial via `search_web`.

## Fase 1 — Inventário e Validação no Host

1. Execute o script de auditoria determinístico (somente leitura):
   ```bash
   ./.agents/skills/kinoite-audit-clean/scripts/audit-repo-and-host.sh
   ```
2. Confirme no output:
   - Sintaxe válida de todos os scripts (`bash -n`, `py_compile`), `JSON`, `TOML` e `XML`;
   - Permissões `+x` nos executáveis e cobertura de 100% em `PROJECTS.md`;
   - Versão real do Fedora/kernel no host e estado dos arquivos upstream em `/run/host/root`, `/proc` e `/sys`.

## Fase 2 — Inspeção de Redundância e Validade

1. Leia [audit-checklist.md](./references/audit-checklist.md) para consultar os critérios detalhados por camada.
2. Para cada arquivo customizado em `files/` e módulo em `recipes/`:
   - **Errado/Inválido:** referências a units, caminhos, flags ou sysfs inexistentes no host (ex.: `After=` para unit ausente, variáveis que quebram 32-bit ou fallbacks).
   - **Redundante com Upstream:** overrides/drop-ins já incorporados no Fedora Kinoite, `bootc`, `systemd` ou kernel recente.
   - **Não Usado:** scripts, symlinks `udev`, aliases ou pacotes RPM sem consumidores reais.
   - **Otimização Não Recomendada:** tweaks agressivos fora do padrão moderno do Fedora/Linux (ex.: rede datacenter em Wi-Fi/desktop, `swappiness` extremo sem necessidade, flags experimentais de GPU em navegador).

## Fase 3 — Confirmação Obrigatória na Web (`search_web`)

Antes de recomendar remoção, alteração ou manutenção de qualquer item suspeito:
1. Pesquise com `search_web` em fontes oficiais/primárias (Fedora Docs/Changes, bootc GitHub/docs, kernel.org/Btrfs docs, ArchWiki, Khronos/LunarG Vulkan, KDE/KWin, NVIDIA Linux docs).
2. Confronte o comportamento documentado na web com o que foi observado no host na Fase 1.
3. Se a pesquisa provar que um item é válido e recomendado para o kernel/Fedora atual (ex.: `dynamic_reclaim`/`periodic_reclaim` ou `vm.page-cluster=0` em ZRAM), preserve-o explicitamente.

## Fase 4 — Relatório e Execução Segura

1. Separe os achados em 4 grupos claros com evidência do host + fonte web:
   - **Erradas / Inválidas**
   - **Redundantes com Base/Upstream**
   - **Scripts / Recursos Não Usados**
   - **Otimizações Não Recomendadas**
2. Aplique as alterações aprovadas mantendo `recipes/`, `PROJECTS.md`, `README.md` e `docs/POST_INSTALL.md` sincronizados.

## Fase 5 — Pós-Validação

1. Reexecute `./.agents/skills/kinoite-audit-clean/scripts/audit-repo-and-host.sh` após a última edição.
2. Confirme com `grep` que não restaram referências órfãs a arquivos, serviços, variáveis ou pacotes removidos.
3. Valide receitas com `bluebuild validate` quando o CLI estiver disponível.
