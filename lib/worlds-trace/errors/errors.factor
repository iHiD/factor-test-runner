USING: accessors classes combinators combinators.short-circuit
continuations debugger environment io io.encodings.utf8 io.files
io.pathnames kernel lexer make math math.parser sequences
source-files.errors strings vocabs.parser words worlds-trace ;
IN: worlds-trace.errors

! The build sends its errors on the calls pipe, and prints them too.

: send-build-event ( fields -- )
    "INTEROP_CALLS" os-env [
        utf8 [ "\t" join print flush ] with-file-appender
    ] [ drop ] if* ;

: (unwrap) ( lexer-error error -- lexer-error cause )
    {
        { [ dup condition? ] [ error>> (unwrap) ] }
        { [ dup source-file-error? ] [ error>> (unwrap) ] }
        { [ dup lexer-error? ] [ nip dup error>> (unwrap) ] }
        [ ]
    } cond ;

! A parse error holds its cause inside the file and the place where the
! lexer stopped.
: unwrap ( error -- lexer-error/f cause ) f swap (unwrap) ;

: parse-error-kind ( cause -- kind )
    { [ no-word-error? ] [ ambiguous-use-error? ] } 1||
    "compile" "syntax" ? ;

! The lexer stops after the token that caused the error, so the token
! starts its length before that.
: token-length ( cause -- n )
    {
        { [ dup no-word-error? ] [ name>> length ] }
        { [ dup unexpected? ] [ got>> dup word? [ name>> ] when dup string? [ length ] [ drop 0 ] if ] }
        [ drop 0 ]
    } cond ;

: start-column ( lexer-error cause -- n )
    [ column>> ] [ token-length ] bi* - 1 + ;

:: send-parse-error ( error -- )
    error unwrap :> ( lexer cause )
    [
        "@error_raised" , cause parse-error-kind ,
        lexer [ line>> number>string ] [ "" ] if* ,
        cause error-name , cause error-text ,
        lexer [
            "file" , "main.factor" ,
            "start_column" , lexer cause start-column number>string ,
        ] when
        "raw" , error error-text ,
    ] { } make send-build-event ;

:: send-compile-error ( error -- )
    [
        "@error_raised" , "compile" ,
        error line#>> [ number>string ] [ "" ] if* ,
        error error>> error-name , error error>> error-text ,
        "file" , error path>> [ file-name ] [ "main.factor" ] if* ,
        "raw" , error error-text ,
    ] { } make send-build-event ;
