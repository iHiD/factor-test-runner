USING: io kernel math ;
FROM: maze => move turn-left can-move? ;
IN: main

: half ( n -- m )
    0 /i 1 + ;

: go ( n -- )
    "x" print
    half .
    1 drop ;

move
4 go
"never" print
