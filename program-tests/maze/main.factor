USING: io kernel ;
FROM: maze => move turn-left can-move? ;
IN: main

: walk ( -- )
    [ can-move? ]
    [ move ] while ;

"Starting" print
walk
turn-left
"Finished" print
