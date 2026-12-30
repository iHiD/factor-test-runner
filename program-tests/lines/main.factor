USING: inverse io kernel math math.parser prettyprint sequences ;
FROM: maze => move turn-left can-move? ;
IN: main

: greet ( -- str )
    "hi" ;

:: add-up ( n -- total )
    0 :> total!
    n [
        total + total!
    ] each-integer
    total ;

: countdown ( n -- )
    dup 0 >
    [ 1 - countdown ]
    [ drop ] if ;

UNION: thing integer string ;

greet print
3 add-up number>string print
3 countdown
move move
[ 1 2 3 ] sum .
6 [ 2 * ] undo .
5 thing? .
1 2 [| a b | a b + ] call( x y -- z ) .
"done" print
