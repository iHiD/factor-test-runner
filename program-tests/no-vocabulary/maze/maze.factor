USING: interop kernel ;
IN: maze

SYNTAX: move "move" 0 [ drop ] add-call ;
SYNTAX: turn-left "turn_left" 0 [ drop ] add-call ;
SYNTAX: can-move? "can_move" 0 [ "true" = ] add-call ;
