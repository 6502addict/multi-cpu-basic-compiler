# basc : compilateur BASIC pour le 2650 (premier jalon)

basc traduit un programme BASIC en assembleur pour `as2650`.
Licence : compilateur PolyForm Noncommercial 1.0.0, runtimes Unlicense (voir README.md).

## Construire

    make
    (ou)  gcc -O2 -std=c99 -o basc basc.c lexer.c parser.c be2650.c -lm

## Utiliser

    basc  -o prog.asm prog.bas          (code machine, rapide)
    basc  -t 2650p -o prog.asm prog.bas (code compact, petit)
    as2650 -x -p prog.pip prog.asm

Puis sur la machine : `L`, envoyer `prog.pip`, et `G440`.

`rt2650.asm` doit être dans le répertoire courant, ou être désigné par
`-r chemin/rt2650.asm`. L'option `-x` de as2650 est obligatoire.

Le source est celui de l'interpréteur : une ligne = un numéro suivi des
instructions. Les lignes sans numéro sont ignorées.

## Les deux cibles

- `-t 2650` (par défaut) : code machine du 2650.
- `-t 2650p` : le programme est traduit en un code compact (un octet
  d'opération suivi des adresses des opérandes), exécuté par une petite
  machine virtuelle ajoutée à la bibliothèque (environ 1,4 Ko).

Mesures dans le simulateur, en instructions 2650 exécutées :

| Programme | `2650p` par rapport à `2650` |
|-----------|------------------------------|
| calculs en flottant | 1,1 à 1,2 fois plus |
| boucles en entiers `%` | 4 fois plus |

Sur `gros.bas`, le code compact est environ 3,5 fois plus petit. Pour un
petit programme, la machine virtuelle fait qu'il n'y gagne rien.

## Les types

| Nom  | Type | Remarques |
|------|------|-----------|
| `A`  | flottant BCD, 6 chiffres | |
| `A%` | entier signé, -32768 à 32767 | erreur en cas de dépassement |
| `A$` | chaîne | |

`A`, `A%` et `A$` sont trois variables différentes. Comme dans
l'interpréteur, seuls 2 caractères du nom comptent.

- `+ - *` entre entiers donnent un entier.
- `/` donne toujours un flottant.
- Un mélange entier et flottant donne un flottant.
- Affecter un flottant à un entier arrondit : `A%=55.88` donne 56.
- Une constante entière devient un entier seulement au contact d'un
  entier : `200*200` donne bien 40000.

## Ce qui est compilé

`LET`, `PRINT` (ou `?`) avec `;`, `,` et `TAB(n)`, `INPUT`, `DIM`,
`IF ... THEN` (numéro de ligne ou instructions), `IF ... GOTO`, `GOTO`,
`GOSUB`, `RETURN` (32 niveaux), `ON ... GOTO/GOSUB`, `FOR ... TO ...
STEP`, `NEXT` (aussi `NEXT J,I`), `DEF FNx(v)=...`, `REM`, `END`,
`STOP`, plusieurs instructions séparées par `:`.

Expressions : `+ - * / ^`, parenthèses, `= <> < > <= >=`, `AND OR NOT`
(vrai = -1, faux = 0).

Fonctions : `ABS SGN INT ROUND SQR RND SIN COS TAN ATN LOG EXP`.

Chaînes : jusqu'à 255 caractères (127 pour une constante ou une saisie),
`+`, comparaisons, `LEN LEFT$ RIGHT$ MID$ STR$ CHR$ ASC VAL`. Chaque
chaîne a sa place fixe de 256 octets.

## Tableaux

- Une ou deux dimensions ; `A`, `A%` et `A$`.
- Les tailles de `DIM` doivent être des constantes : `DIM A(20),B%(5,7)`.
- Sans `DIM`, un tableau va de 0 à 10.
- Un indice hors limites donne `VALUE ERROR`.
- Les tableaux et les chaînes sont placés hors de la première page. Le
  compilateur refuse le programme s'ils ne tiennent pas avant H'7F00'.
  Une chaîne coûte 256 octets : `DIM N$(50)` prend environ 13 Ko.

## INPUT

`INPUT "texte";A,B$,C%(3)`. Le `? ` suit le texte, les valeurs sont
séparées par des virgules. Seules des constantes sont acceptées pour un
nombre (l'interpréteur accepte des expressions) ; sinon `REDO` et la
valeur est redemandée.

## READ, DATA, RESTORE

Les éléments d'un `DATA` sont lus dans l'ordre des lignes. Un élément sans
guillemets perd les blancs du début et de la fin ; avec des guillemets il
peut contenir `,` et `:`. `READ A` convertit le texte comme `VAL` : un texte
qui n'est pas un nombre donne 0, sans erreur. `RESTORE` revient au premier
élément. `OUT OF DATA` quand il n'en reste plus.

## Pas encore

`FRE`. Le compilateur le signale avec le numéro de ligne.

Chaque élément d'un tableau de chaînes réserve 256 octets : `DIM A$(200)`
demande 51 Ko et ne tient pas.

## Super Star Trek

`superstartrek.bas` (425 lignes, 20 Ko) ne tient qu'avec la cible
compacte :

    basc -t 2650p -o trek.asm superstartrek.bas
    as2650 -x -p trek.pip trek.asm

## Différences avec l'interpréteur

- `NEXT` est associé au `FOR` à la compilation, d'après l'ordre du texte,
  et non pendant l'exécution.
- Une boucle `FOR I%=...` dont le compteur dépasserait 32767 à la sortie
  s'arrête sur `OVERFLOW ERROR`. `FOR I%=1 TO 32767` est donc impossible.
- `TAB` n'est permis que dans `PRINT`.

## Mémoire

| Adresses | Contenu |
|----------|---------|
| 0440-1FFF | bibliothèque, variables, constantes numériques, code |
| 2000-2DFF | mathématiques (seulement si le programme s'en sert) |
| jusqu'à 7EFF | suite du code, puis les textes |
| haut de la mémoire, fin en 7EFF | chaînes et tableaux |

La bibliothèque de base prend environ 2,6 Ko, `INPUT` environ 0,6 Ko et
les mathématiques environ 3,5 Ko.

Le code est réparti automatiquement sur les pages de 8 Ko du 2650. Hors
de la première page, les variables sont atteintes par adressage
indirect, avec une table d'adresses à la fin de chaque page : la taille
du code est la même, l'exécution est seulement un peu plus lente. Les
variables et les constantes numériques doivent tenir dans la première
page.

Si tout ne tient pas, le compilateur répond
`program too big for the memory`. Le code compilé prend beaucoup plus de
place que le programme dans l'interpréteur.

## Ajouter un autre processeur

`lexer.c` et `parser.c` ne dépendent pas de la machine : ils produisent
un code intermédiaire à trois adresses, décrit dans `basc.h`. Il faut
écrire un fichier comme `be2650.c` et sa bibliothèque d'exécution, puis
ajouter le backend à la table de `basc.c` (option `-t`).