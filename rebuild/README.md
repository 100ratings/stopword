# Stopword Base (rebuild)

Nova estrutura independente em `/rebuild/`. O app original na raiz continua intacto.
A versão 0.1.1 apresenta o cronômetro em uma interface própria, com fundo escuro,
dígitos grandes, estados pronto/contando/parado, volta atual e navegação entre
cronômetro e configurações. Os recursos especiais do Stopword ainda não foram
migrados.

## Arquivos

- `index.html`: estrutura e configuração instalável, viewport e recursos versionados
- `styles.css`: layout fluido, fundo contínuo, safe areas nos componentes e rolagem natural
- `app.js`: ligação entre interface, cronômetro, configurações e atualização
- `timer.js`: motor do cronômetro e serialização de estado
- `updates.js`: lógica de comparação, tratamento de falhas e navegação de atualização
- `version.json`: versão remota publicada
- `site.webmanifest` e `icons/`: identidade e escopo exclusivos da PWA
- `tests/`: testes automatizados sem dependências externas

## PWA e tela inteira

A PWA solicita `display: standalone` e utiliza `viewport-fit=cover`, fundo coerente,
`100dvh` com fallback `100vh` e safe areas nos componentes relevantes. Não desativa
zoom nem gestos do sistema, não força altura pela tela física e não usa a meta legada
black-translucent como padrão. A barra de status, Dynamic Island e Home Indicator
continuam sob controle do iOS. A seção Diagnóstico da tela mostra a geometria real
do viewport e os insets, sem enviar informações para qualquer servidor.

No iPhone, instalar pelo Safari em Adicionar à Tela de Início. O nome é Stopword Base
e o escopo é apenas `/rebuild/`, portanto não substitui o app original. Não há
service worker para evitar cache concorrente nesta etapa; não há garantia de
funcionamento offline em uma nova carga.

## Atualizações

Uma consulta inicial sem cache e com timestamp, comparação semântica de três
componentes, recarga automática apenas se a versão remota for maior e não estiver
já solicitada na URL. Não há polling nem nova consulta no retorno do segundo plano.
Verificar atualiza apenas o estado; Atualizar aplicativo faz a navegação versionada.
Erros e versões inválidas mantêm a interface utilizável.

O estado do cronômetro é persistido sob `stopword.rebuild.timer.v1`.
Não há limpeza de localStorage, IndexedDB ou cache. Nenhuma chave do app original
é usada. Em cada release, atualizar de forma atômica VERSION em app.js,
version.json, todas as URLs versionadas de scripts, estilos, manifesto e ícones.
As importações de módulos JS também possuem versão.

## Testar

`npm test` dentro de rebuild (Node 18+). Para teste local no navegador, abra o
diretório por um servidor HTTP, por exemplo `python -m http.server 8080` na
raiz do repositório, e acesse /rebuild/.

Antes de promover a base para o app principal, validar no iPhone físico,
em Safari e PWA instalada, retrato e paisagem, rolagem e retorno da multitarefa,
e comparar o diagnóstico de viewport com a tela.
