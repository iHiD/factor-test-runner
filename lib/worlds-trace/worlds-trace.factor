USING: accessors arrays classes continuations debugger definitions
destructors environment grouping init inverse io io.streams.plain
io.streams.string kernel math math.parser namespaces prettyprint
prettyprint.config sequences sequences.generalizations splitting
strings vocabs words ;
IN: worlds-trace

! The build sets this to main.factor's path while it parses the file, so
! the parser instruments that file and no other.
SYMBOL: main-path

! The traced build sets this. An untraced program prints to stdout.
SYMBOL: traced?

SYMBOL: events
SYMBOL: current-line
SYMBOL: lines-sent
! Each call to one of the program's words that will return to its caller,
! as the caller's line and the word.
SYMBOL: calls

CONSTANT: line-limit 10000

: escape ( str -- str' )
    "\\" "\\\\" replace "\t" "\\t" replace
    "\n" "\\n" replace "\r" "\\r" replace ;

: send ( fields -- )
    events get-global [ [ "\t" join ] dip stream-print ] [ drop ] if* ;

! The program's output waits here until the line changes, and is then
! sent with the line that printed it.
SYMBOL: pending

: send-stdout ( -- )
    pending get-global [
        dup empty? [ drop ] [
            [ "@stdout_written" current-line get-global [ number>string ] [ "" ] if* ] dip
            >string escape 3array send
            SBUF" " clone pending set-global
        ] if
    ] when* ;

TUPLE: worlds-writer ;
INSTANCE: worlds-writer plain-writer
M: worlds-writer stream-element-type drop +character+ ;
M: worlds-writer stream-write drop pending get-global push-all ;
M: worlds-writer stream-write1 drop pending get-global push ;
M: worlds-writer stream-nl drop CHAR: \n pending get-global push ;
M: worlds-writer stream-flush drop ;
M: worlds-writer dispose drop ;

! Macro bodies run while the build compiles, and nothing is sent then,
! because events is only set when the program starts.
: tracing? ( -- ? )
    events get-global [ lines-sent get-global line-limit <= ] [ f ] if ;

! Line n is about to run.
: L ( n -- )
    send-stdout
    dup current-line set-global
    tracing? [
        lines-sent [ 1 + ] change-global
        number>string lines-sent get-global line-limit >
        "@lines_stopped" "@line_started" ? swap 2array send
    ] [ drop ] if ;

! A call has returned into line n.
: R ( n -- ) send-stdout current-line set-global ;

! The program is about to call the world, so its output so far goes first.
: S ( -- ) send-stdout ;

: format-value ( value -- str )
    [
        100 length-limit set 4 nesting-limit set 1000000 margin set
        unparse escape
    ] with-scope ;

! Line n set the local called name to value.
: V ( value name n -- )
    tracing? [
        number>string swap rot format-value
        [ "@variable_changed" ] 3dip 4array send
    ] [ 3drop ] if ;

! The program is about to call word from line n.
: C ( n word -- ) 2array calls get-global push ;

! The call made by the last C has returned to line n.
: B ( n -- )
    send-stdout
    calls get-global [ pop* ] unless-empty current-line set-global ;

! inverse's undo reads a quotation's words, so it has to skip the markers.
\ L 1 [ drop [ ] ] define-pop-inverse
\ R 1 [ drop [ ] ] define-pop-inverse
\ B 1 [ drop [ ] ] define-pop-inverse
\ C 2 [ 2drop [ ] ] define-pop-inverse

: finish ( -- ) send-stdout events get-global [ stream-flush ] when* ;

: error-text ( error -- str )
    [ error. ] with-string-writer [ "\n " member? ] trim escape ;

! Factor's own errors are arrays, and the debugger names them.
: error-name ( error -- str )
    dup vm-error? [ vm-errors nth first name>> "." ?tail drop ] [ class-of name>> ] if ;

: student-word? ( obj -- ? )
    dup word? [ where [ first "main.factor" = ] [ f ] if* ] [ drop f ] if ;

! The program's words on the stack when the error was thrown, innermost
! first. A word that made a tail call has no frame.
: error-words ( -- words )
    error-continuation get-global call>> callstack>array
    3 <groups> [ first ] map [ student-word? ] filter ;

! Each frame's line is the line it called the frame inside it from, which
! C recorded. If the record names another word, as when a word passed to
! each makes the call, the line is unknown.
:: frame-lines ( words -- lines )
    calls get-global clone :> stack
    words length <iota> [| i |
        i zero? [ current-line get-global ] [
            stack ?last dup [ second i 1 - words nth eq? ] [ drop f ] if
            [ stack pop first ] [ f ] if
        ] if
    ] map ;

: line-text ( n/f -- str ) [ number>string ] [ "" ] if* ;

: send-error ( error -- )
    [ "@error_raised" "runtime" current-line get-global line-text ] dip
    [ error-name ] [ error-text ] bi 5 narray send
    error-words dup frame-lines [
        line-text "main.factor" rot name>> [ "@error_frame_added" ] 3dip 4array send
    ] 2each ;

! The interop library sends program_started on the first world call. The
! tracer connects first, so every line comes after program_started, and it
! writes to the same stream as the calls, so both stay in order.
: connect ( -- )
    "INTEROP_CALLS" os-env "open-pipes" "interop" lookup-word and
    [ execute( -- ) ] when*
    "calls" "interop" lookup-word [ get-global ] [ f ] if* events set-global ;

! The program's output goes to the tracer's buffer while the tracer has
! somewhere to send it.
: (run) ( quot -- )
    events get-global traced? get-global and [
        SBUF" " clone pending set-global
        worlds-writer new [ call( -- ) ] with-output-stream*
    ] [ call( -- ) ] if ;

: run-program ( quot -- )
    0 lines-sent set-global f current-line set-global
    V{ } clone calls set-global
    connect
    [ finish ] "worlds-trace" add-shutdown-hook
    [ (run) ] [ send-stdout dup send-error finish rethrow ] recover finish ;
