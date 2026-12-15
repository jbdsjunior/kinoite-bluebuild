# Plano de diretivas de agentes — kinoite-bluebuild

## Objetivo
- Fixar o conjunto ideal de diretivas deste projeto.
- Manter o menor custo de tokens em cada rodada de manutenção.
- Manter um único SSOT por tipo de fato.
- Manter a raiz apenas como ponteiro obrigatório.

## Sempre carregado
- Carregar o AGENTS local como processo e validação.
- Carregar a raiz de Projetos apenas pelo ponteiro inicial.
- Manter o ponteiro para as regras globais da máquina Flatpak.
- Manter a governança curta entre AGENTS e PROJECTS.
- Manter o fluxo curto de resposta e sincronização de mapas.
- Manter o anti-slop nativo como equivalente ao fechamento padrão.
- Manter o Git com add nomeado e revisão do diff em cache.
- Manter a validação pré-commit resumida no AGENTS local.
- Manter a consulta em PROJECTS somente como índice de seções.

## Sob demanda
- Abrir PROJECTS somente na seção do símbolo localizado.
- Usar a seção de Receitas para receita e pacotes.
- Usar a seção de Kernel para kargs e NVIDIA e MOK.
- Usar a seção de Armazenamento para sysctl e ZRAM e DNS e Btrfs.
- Usar a seção de Serviços para timers e units e Podman e TPM.
- Usar a seção de Desktop para KDE e terminal e fontes.
- Usar a seção de IA para ROCm e CDI e virtualização e nuvem.
- Usar a seção de CI para workflows e assinatura.
- Abrir README somente na tarefa externa correspondente.
- Abrir SECURITY somente na tarefa de segurança correspondente.
- Abrir o guia de pós-instalação somente na tarefa correspondente.

## Duplicação a eliminar
- Não repetir na íntegra regras da raiz neste repo.
- Não repetir na íntegra regras globais neste repo.
- Não copiar comentários do arquivo alvo para PROJECTS.
- Não transformar README em segundo SSOT de arquitetura.
- Não transformar SECURITY em cópia de invariantes de PROJECTS.
- Não manter contagens estáticas em documentos.
- Não manter IDs internos em documentos ou comentários.
- Não repetir fatos de PROJECTS em comentários de código.
- Manter PROMPT apenas como intenção e registro datado local.

## Diretórios
- Não criar diretório novo para diretivas de agente.
- Manter docs apenas para planos e pós-instalação.
- Manter files e recipes e scripts nos papéis atuais.
- Criar subdiretório novo só com decisão registrada.
- Exigir economia de tokens comprovada antes de nova pasta.

## Nomes de arquivos de agente e mapas
- Manter o AGENTS local fora do Git por decisão do projeto.
- Manter CLAUDE e GEMINI apenas como links descartáveis.
- Apontar os links descartáveis somente para o AGENTS local.
- Manter o arquivo ignore apenas como ponteiro para o ignore de agente.
- Manter PROJECTS como SSOT de arquitetura indexado por seção.
- Manter README e SECURITY como derivados públicos de PROJECTS.
- Manter o guia de pós-instalação em docs como derivado operacional.
- Manter planos de diretivas versionáveis em docs com data no nome.

## Rotina mínima por tipo de edição
- Receita ou pacote abre AGENTS e a seção de Receitas e o alvo.
- Kernel abre a seção de Kernel e o alvo localizado.
- Sistema abre a seção ligada ao serviço ou ao parâmetro.
- Área de trabalho abre a seção de Desktop e o alvo localizado.
- IA abre a seção de IA e o alvo localizado.
- CI abre a seção de CI e apenas o workflow alvo.
- Arquivo novo exige sincronia imediata em PROJECTS.
- Mudança roda a validação resumida e a sintaxe do alvo.
- Leitura ampla de arquivos longos delega ao subagente explore.

## Ponteiros entre projetos
- A rede WARP em runtime mora no projeto warp irmão.
- Perfis WireGuard do host são importados no host vivo.
- A imagem e o systemd local moram neste repo.
- O cluster Proton mora no repo oracle-vps irmão.
- Espelhos de hub não entram neste repo de host.
- Esta imagem é o host e não sincroniza com o cluster.
- Ponteiros cruzados usam apenas caminho relativo entre irmãos.

## Migração em rodadas futuras
- Conferir o teto de sessenta linhas e quatro KB do AGENTS local.
- Remover do AGENTS qualquer regra já coberta por ponteiro.
- Manter a consulta em PROJECTS somente como índice de seções.
- Conferir se o AGENTS local segue fora do Git.
- Conferir se os links descartáveis seguem mirando o AGENTS local.
- Conferir se o arquivo ignore segue apontando ao ignore de agente.
- Conferir os ponteiros com warp e oracle-vps nos dois lados.
- Atualizar só o índice após renomear seção de PROJECTS.
- Não versionar o AGENTS local sem decisão explícita do dono.
- Executar a migração somente em rodada futura dedicada.
