USING: formatting io kernel math math.parser prettyprint sequences ;
FROM: maze => move turn-left can-move? ;
IN: main

: shout ( str -- )
    "!" append print ;

: add-up ( n -- total )
    "adding" print
    <iota> sum ;

"a" print move "b" print move
"no newline" write
4 add-up number>string print
"hi" shout "there" print
42 "%d\titems\n" printf
{ 1 2 } .
"end" write
