USING: accessors arrays combinators concurrency.locks environment io
io.encodings.utf8 io.files kernel lexer locals math math.parser
namespaces sequences sequences.generalizations splitting strings
system ;
IN: interop

SYMBOL: calls
SYMBOL: replies
SYMBOL: lock

lock [ <lock> ] initialize

! Nothing in the program's code can catch exit, and no cleanup form runs.
: stop ( code -- * ) flush exit ;

: text ( value -- string )
    {
        { [ dup string? ] [ ] }
        { [ dup number? ] [ number>string ] }
        { [ dup t eq? ] [ drop "true" ] }
        [ drop "false" ]
    } cond ;

: request ( args name line -- reply )
    number>string 2array swap [ text ] map append "\t" join
    calls get-global [ stream-print ] [ stream-flush ] bi
    replies get-global stream-readln [ "" ] unless* "\t" split1 swap
    {
        { "ok" [ [ "" ] unless* ] }
        { "done" [ 0 stop ] }
        [ 1 stop ]
    } case ;

! Loading this file runs no code, because the build loads it too.
! So the first call opens the pipes and sends program_started.
: open-pipes ( -- )
    "INTEROP_CALLS" os-env utf8 <file-writer> calls set-global
    "INTEROP_REPLIES" os-env utf8 <file-reader> replies set-global
    { } "program_started" 0 request drop ;

: exec ( args name line -- reply )
    lock get-global [
        calls get-global [ open-pipes ] unless request
    ] with-lock ;

! A word can't see the line of the code that called it. So each of a
! world's functions is a parsing word, which adds a call to exec with the
! line the parser is on. On line 4, "move" becomes
! 0 narray "move" 4 interop:exec drop
:: add-call ( accum name #args result -- accum )
    accum #args suffix! \ narray suffix! name suffix!
    lexer get line>> suffix! \ exec suffix! result append! ;
