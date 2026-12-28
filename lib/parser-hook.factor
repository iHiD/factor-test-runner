! Loaded by bin/build-program.sh before it parses main.factor. It replaces
! words of Factor's parser, so that the code parsed from main.factor calls
! the tracer in worlds-trace. Every other file parses as before.
USING: accessors arrays combinators fry kernel lexer locals.types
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
    inst end and [ accum worlds-add-params last! accum! ] when
    [
        ?scan-datum :> d
        lexer get line>> :> n
        ret [
            ret n = d end eq? not and [ n accum push \ R accum push ] when
            f ret!
        ] when
        {
            { [ d end eq? ] [ f ] }
            { [ d not ] [ end throw-unexpected-eof ] }
            { [ d delimiter? ] [ end d unexpected ] }
            { [ d parsing-word? ] [
                accum length :> before
                f worlds-body? [ accum d execute-parsing ] with-variable accum!
                inst [
                    accum before tail :> added
                    added [ [ word? ] [ multi-def? ] bi or ] any?
                    values? added [ quotation? not ] any? and or
                    n last = not and [
                        before accum shorten
                        accum n last worlds-mark last! accum!
                        added accum push-all
                    ] when
                    accum ?last multi-def? [
                        accum ?last locals>> [ accum swap n worlds-value accum! ] each
                    ] when
                ] when
                t ] }
            [
                inst [
                    accum ?last quotation? :> after-quotation?
                    d word? values? d quotation? not and or
                    [ accum n last worlds-mark last! accum! ] when
                    d word? [
                        d vocabulary>> current-vocab name>> =
                        after-quotation? or [ n ret! ] when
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
