! Loaded by bin/build-program.sh before it parses main.factor. It replaces
! words of Factor's parser, so that the code parsed from main.factor calls
! the tracer in worlds-trace. Every other file parses as before.
USING: accessors arrays combinators fry kernel lexer locals.types math
namespaces quotations sequences source-files vocabs.parser words
worlds-trace ;
IN: parser

SYMBOL: worlds-body?
SYMBOL: worlds-params

: worlds-main-file? ( -- ? )
    main-path get-global
    [ current-source-file get [ path>> ] [ f ] if* = ] [ f ] if* ;

! An array such as UNION:'s list also ends with ;, so ; counts only for
! the body of a definition.
: worlds-instrument? ( end -- ? )
    worlds-main-file? [
        {
            { [ dup \ ; eq? ] [ drop worlds-body? get ] }
            [ { f POSTPONE: ] } member-eq? ]
        } cond
    ] [ drop f ] if ;

: parse-definition ( -- quot )
    t worlds-body? [ \ ; parse-until ] with-variable >quotation ;

: worlds-mark ( accum n last -- accum last' )
    2dup = [ drop ] [ drop [ suffix! \ L suffix! ] keep ] if ;

! A world's words are parsing words that add a call to interop:exec.
: worlds-calls-world? ( added -- ? )
    [ dup word? [ vocabulary>> "interop" = ] [ drop f ] if ] any? ;

! A call made on line ret has returned. If more code follows on the same
! line, the tracer has to know the line again. Code that follows on a
! later line starts with its own marker, and a call at the end of a
! quotation is a tail call, which a marker after it would stop being.
! A call to one of the program's words also told the tracer about the
! call, with C, so the tracer forgets it with B.
: worlds-return ( accum ret n call-at -- accum )
    [ drop suffix! \ worlds-trace:B suffix! ]
    [ over = [ suffix! \ R suffix! ] [ drop ] if ] if ;

: worlds-value ( accum local n -- accum )
    [ [ suffix! ] [ name>> suffix! ] bi ] dip suffix! \ V suffix! ;

! The parameters of a :: word or a [| quotation get a step on the line
! that names them, before the body's first line.
: worlds-add-params ( accum -- accum line/f )
    worlds-params get-global f worlds-params set-global [
        first2 swap dup empty? [ 2drop f ] [
            [ [ suffix! \ L suffix! ] keep ] dip
            swap [ '[ _ worlds-value ] each ] keep
        ] if
    ] [ f ] if* ;

! A parsing word that adds nothing, such as a comment, leaves a call
! that came before it waiting for the next token.
!
! A literal does nothing when it runs, so the line's marker goes before
! the first word that is called on that line. In a definition's body or at
! the top level, a line of plain values also gets a marker, so a word such
! as : greet ( -- str ) "hi" ; shows its line. Inside [ ] the values stay
! as they are, because a quotation can be data, as in [ 1 2 3 ] sum.
:: (parse-until) ( accum! end -- accum )
    end worlds-instrument? :> inst
    inst end \ ] eq? not and :> values?
    f :> last!
    f :> ret!
    f :> call-at!
    inst end and [ accum worlds-add-params last! accum! ] when
    [
        ?scan-datum :> d
        lexer get line>> :> n
        {
            { [ d end eq? ] [
                call-at [ dup 3 + accum delete-slice ] when* f
            ] }
            { [ d not ] [ end throw-unexpected-eof ] }
            { [ d delimiter? ] [ end d unexpected ] }
            { [ d parsing-word? ] [
                accum length :> before
                f worlds-body? [ accum d execute-parsing ] with-variable accum!
                inst [
                    accum before tail :> added
                    added empty? [
                        before accum shorten
                        ret [ accum ret n call-at worlds-return accum! f ret! f call-at! ] when
                        added [ [ word? ] [ multi-def? ] bi or ] any?
                        values? added [ quotation? not ] any? and or
                        [ accum n last worlds-mark last! accum! ] when
                        added worlds-calls-world? [ \ worlds-trace:S accum push ] when
                        added accum push-all
                    ] unless
                    accum ?last multi-def? [
                        accum ?last locals>> [ accum swap n worlds-value accum! ] each
                    ] when
                ] when
                t ] }
            [
                inst [
                    ret [ accum ret n call-at worlds-return accum! f ret! f call-at! ] when
                    accum ?last quotation? :> after-quotation?
                    d word? values? d quotation? not and or
                    [ accum n last worlds-mark last! accum! ] when
                    ! A file with no IN: has no current vocabulary, and
                    ! current-vocab would throw.
                    d word? [
                        d vocabulary>> manifest get current-vocab>> [ name>> ] [ f ] if* = [
                            accum length call-at!
                            n accum push d <wrapper> accum push \ worlds-trace:C accum push
                        ] when
                        call-at after-quotation? or [ n ret! ] when
                    ] when
                ] when
                d accum push
                inst d local-writer? and [
                    accum d "local-reader" word-prop n worlds-value accum!
                ] when
                t
            ]
        } cond
    ] loop accum ;

USING: effects.parser locals.parser parser ;
IN: locals.parser

: worlds-stash-params ( vars -- vars )
    parser:worlds-main-file? [
        dup lexer get line>> 2array parser:worlds-params set-global
    ] when ;

: parse-locals ( -- effect vars assoc )
    scan-effect
    dup in>> [ dup pair? [ first ] when ] map make-locals
    [ worlds-stash-params ] dip ;

: parse-local-defs ( -- words assoc )
    "|" parse-tokens make-locals [ worlds-stash-params ] dip ;
