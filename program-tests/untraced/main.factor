USING: kernel macros sequences ;
FROM: maze => move turn-left can-move? ;
IN: main

! The tracer adds a marker to this quotation, so it is longer.
MACRO: two-words ( -- quot ) [ dup drop ] length 2 assert= [ move ] ;
: walk ( -- ) two-words ;
walk
