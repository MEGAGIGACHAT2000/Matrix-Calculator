#токенизатор
struct Token
    kind::Symbol
    value::Any
    start::Int
    stop::Int
end

function _normalize_float(s::String)
    if endswith(s, ".") s *= "0" end
    if startswith(s, ".") s = "0" * s end
    s = replace(s, r"\.(e|E)" => ".0\\1")
    return s
end

function _scan_number(source::String, i::Int)
    start = i
    n = lastindex(source)
    has_dot = false
    has_exp = false
    while i <= n
        c = source[i]
        if isdigit(c)
            i = nextind(source, i)
        elseif c == '.' && !has_dot && !has_exp
            has_dot = true
            i = nextind(source, i)
        elseif (c == 'e' || c == 'E') && !has_exp
            j = nextind(source, i)
            if j <= n && (source[j] == '+' || source[j] == '-')
                j = nextind(source, j)
            end
            if j <= n && isdigit(source[j])
                has_exp = true
                i = j
                while i <= n && isdigit(source[i])
                    i = nextind(source, i)
                end
            else
                break
            end
        else
            break
        end
    end
    num_str = source[start:prevind(source, i)]

    #мнимая часть
    if i <= n && source[i] == 'j'
        im_val = tryparse(Float64, num_str)
        im_val === nothing && (im_val = tryparse(Float64, _normalize_float(num_str)))
        im_val === nothing && throw(ParserError("Некорректное число: $num_str"))
        i = nextind(source, i)
        return i, Complex(0.0, im_val)
    end

    val = if has_dot || has_exp
        f = tryparse(Float64, num_str)
        f === nothing && (f = tryparse(Float64, _normalize_float(num_str)))
        f === nothing && throw(ParserError("Некорректное число: $num_str"))
        f
    else
        v = tryparse(Int, num_str)
        if v === nothing
            f = tryparse(Float64, num_str)
            f === nothing && throw(ParserError("Некорректное число: $num_str"))
            f
        else
            v
        end
    end
    return i, val
end

function tokenize(source::String)::Vector{Token}
    tokens = Token[]
    i = firstindex(source)
    n = lastindex(source)
    depth = 0
    while i <= n
        c = source[i]
        #перевод строки вне скобок, значит разделитель операторов
        if c == '\n' && depth == 0
            push!(tokens, Token(:OP, ";", i, i))
            i = nextind(source, i)
            continue
        end
        if isspace(c)
            i = nextind(source, i)
            continue
        end
        if c == '#'
            while i <= n && source[i] != '\n'
                i = nextind(source, i)
            end
            continue
        end
        start = i

        #число
        if isdigit(c) || (c == '.' && nextind(source, i) <= n &&
                          isdigit(source[nextind(source, i)]))
            ni, val = _scan_number(source, i)
            push!(tokens, Token(:NUMBER, val, start, prevind(source, ni)))
            i = ni
            continue
        end

        #идентификатор
        if isletter(c) || c == '_'
            j = nextind(source, i)
            while j <= n && (isletter(source[j]) || isdigit(source[j]) || source[j] == '_')
                j = nextind(source, j)
            end
            name = source[start:prevind(source, j)]
            push!(tokens, Token(:NAME, name, start, prevind(source, j)))
            i = j
            continue
        end

        #3-символьный оператор
        sub = SubString(source, i)
        if startswith(sub, "**=")
            j = nextind(source, i); j = nextind(source, j); j = nextind(source, j)
            push!(tokens, Token(:OP, "**=", start, prevind(source, j)))
            i = j
            continue
        end
        #2-символьные
        matched = false
        for op2 in ("**", "+=", "-=", "*=", "/=", "@=")
            if startswith(sub, op2)
                j = nextind(source, i); j = nextind(source, j)
                push!(tokens, Token(:OP, op2, start, prevind(source, j)))
                i = j
                matched = true
                break
            end
        end
        matched && continue

        #1-символьные
        if c in ('+', '-', '*', '/', '@', '=', '(', ')', '[', ']', ',', ';', '.')
            if c == '(' || c == '['
                depth += 1
            elseif c == ')' || c == ']'
                depth -= 1
                depth < 0 && throw(ParserError("Лишняя закрывающая скобка"))
            end
            push!(tokens, Token(:OP, string(c), start, start))
            i = nextind(source, i)
            continue
        end

        throw(ParserError("Недопустимый символ: $(repr(c)) в позиции $i"))
    end
    depth != 0 && throw(ParserError("Несбалансированные скобки"))
    return tokens
end

#состояние парсера
mutable struct _ParserState
    tokens::Vector{Token}
    pos::Int
    source::String
    env::Dict{String, Any}
    history::Vector{Tuple{String, Any}}
end

_peek(p::_ParserState)  = p.tokens[p.pos]
_peek2(p::_ParserState) = p.pos < length(p.tokens) ? p.tokens[p.pos + 1] : p.tokens[end]
_advance!(p::_ParserState) = (t = p.tokens[p.pos]; p.pos += 1; t)
_cur_op(p::_ParserState, v::String) = _peek(p).kind == :OP && _peek(p).value == v

function _stmt_source(p::_ParserState, first_tok::Int, last_tok::Int)
    return p.source[p.tokens[first_tok].start : p.tokens[last_tok].stop]
end

#таблицы функций и свойств
const FUNCTIONS = Dict{String, Function}(
    "det" => m -> determinant(m),
    "inv" => m -> inverse(m),
    "rank" => m -> rank_mat(m),
    "trace" => m -> trace(m),
    "transpose" => m -> transpose_mat(m),
    "solve" => (A, b) -> begin
        x = solve_gauss(A, b)
        Mat([Number[v] for v in x])
    end,
)

const ATTRIBUTES = Dict{String, Function}(
    "T" => m -> transpose_mat(m),
    "det" => m -> determinant(m),
    "rank" => m -> rank_mat(m),
    "trace" => m -> trace(m),
    "inv" => m -> inverse(m),
    "rows" => m -> m.rows,
    "cols" => m -> m.cols,
    "shape" => m -> [m.rows, m.cols],
    "is_square" => m -> is_square(m),
)

#применение операций
function _apply_binop(op::String, left, right)
    try
        if op == "+"
            return left + right
        elseif op == "-"
            return left - right
        elseif op == "*"
            return left * right
        elseif op == "/"
            if right isa Number && right == 0
                throw(OperationError("Деление на ноль"))
            end
            return left / right
        elseif op == "@"
            if !(left isa Mat) || !(right isa Mat)
                throw(OperationError("Оператор @ требует двух матриц"))
            end
            return matmul(left, right)
        elseif op == "**"
            if left isa Mat && !(right isa Integer)
                throw(OperationError("Степень должна быть неотрицательным целым"))
            end
            return left ^ right
        end
    catch e
        if e isa OperationError
            rethrow(e)
        elseif e isa DivideError
            throw(OperationError("Деление на ноль"))
        elseif e isa MethodError
            throw(OperationError("Несовместимые операнды: $(typeof(left)) и $(typeof(right))"))
        elseif e isa DomainError
            throw(OperationError("Математическая ошибка: $(e)"))
        else
            throw(OperationError("Ошибка при вычислении: $(e)"))
        end
    end
    throw(ParserError("Оператор $op не поддерживается"))
end

function _apply_function(name::String, args::Vector{Any})
    if !haskey(FUNCTIONS, name)
        throw(ParserError("Неизвестная функция: $name"))
    end
    try
        return FUNCTIONS[name](args...)
    catch e
        if e isa OperationError
            rethrow(e)
        elseif e isa MethodError
            throw(ParserError("Неверные аргументы для $name(): $(e)"))
        else
            throw(OperationError("$name: $(e)"))
        end
    end
end

function _apply_attribute(base, attr::String)
    if !(base isa Mat)
        throw(ParserError("Свойство .$attr доступно только для матриц"))
    end
    if !haskey(ATTRIBUTES, attr)
        throw(ParserError("Неизвестное свойство: .$attr"))
    end
    return ATTRIBUTES[attr](base)
end

#рекурсивный спуск
function _parse_program!(p::_ParserState)
    stmts = Any[]
    while _peek(p).kind != :EOF
        while _cur_op(p, ";")
            _advance!(p)
        end
        _peek(p).kind == :EOF && break

        result = _parse_stmt!(p)
        push!(stmts, result)

        _peek(p).kind == :EOF && break
        if !_cur_op(p, ";")
            throw(ParserError("Ожидался ';' или конец выражения, получено: $(_peek(p).value)"))
        end
        _advance!(p)
    end
    isempty(stmts) && throw(ParserError("Пустое выражение"))
    return stmts[end]
end

const _AUG_OPS = ("=", "+=", "-=", "*=", "/=", "@=", "**=")

function _parse_stmt!(p::_ParserState)
    start_tok = p.pos
    t1 = _peek(p)
    t2 = _peek2(p)

    if t1.kind == :NAME && t2.kind == :OP && t2.value in _AUG_OPS
        name = t1.value
        op = t2.value
        _advance!(p); _advance!(p)
        rhs = _parse_expr!(p)
        end_tok = p.pos - 1
        src = _stmt_source(p, start_tok, end_tok)

        result = if op == "="
            rhs
        else
            if !haskey(p.env, name)
                throw(ParserError("Неизвестная переменная: $name"))
            end
            current = p.env[name]
            binop = op[1:end-1]  # "**=" -> "**", "+=" -> "+"
            _apply_binop(binop, current, rhs)
        end

        p.env[name] = result
        push!(p.history, (src, result))
        return result
    end

    #просто выражение
    result = _parse_expr!(p)
    end_tok = p.pos - 1
    src = _stmt_source(p, start_tok, end_tok)
    push!(p.history, (src, result))
    return result
end

_parse_expr!(p::_ParserState) = _parse_additive!(p)

function _parse_additive!(p::_ParserState)
    left = _parse_multiplicative!(p)
    while _cur_op(p, "+") || _cur_op(p, "-")
        op = _advance!(p).value
        right = _parse_multiplicative!(p)
        left = _apply_binop(op, left, right)
    end
    return left
end

function _parse_multiplicative!(p::_ParserState)
    left = _parse_unary!(p)
    while _cur_op(p, "*") || _cur_op(p, "/") || _cur_op(p, "@")
        op = _advance!(p).value
        right = _parse_unary!(p)
        left = _apply_binop(op, left, right)
    end
    return left
end

function _parse_unary!(p::_ParserState)
    if _cur_op(p, "+") || _cur_op(p, "-")
        op = _advance!(p).value
        val = _parse_unary!(p)
        if op == "-"
            return -val
        else
            return val
        end
    end
    return _parse_power!(p)
end

function _parse_power!(p::_ParserState)
    base = _parse_postfix!(p)
    if _cur_op(p, "**")
        _advance!(p)
        exp = _parse_unary!(p)
        return _apply_binop("**", base, exp)
    end
    return base
end

function _parse_postfix!(p::_ParserState)
    val = _parse_primary!(p)
    while _cur_op(p, ".")
        _advance!(p)
        tok = _peek(p)
        if tok.kind != :NAME
            throw(ParserError("Ожидалось имя свойства после '.'"))
        end
        _advance!(p)
        val = _apply_attribute(val, tok.value)
    end
    return val
end

function _parse_primary!(p::_ParserState)
    tok = _peek(p)

    if tok.kind == :NUMBER
        _advance!(p)
        return tok.value
    end

    if tok.kind == :NAME
        _advance!(p)
        name = tok.value
        if name == "True" || name == "False"
            throw(ParserError("Логические константы не поддерживаются"))
        end
        #вызов функции?
        if _cur_op(p, "(")
            _advance!(p)
            args = Any[]
            if _cur_op(p, ")")
                _advance!(p)
            else
                push!(args, _parse_expr!(p))
                while _cur_op(p, ",")
                    _advance!(p)
                    push!(args, _parse_expr!(p))
                end
                if !_cur_op(p, ")")
                    throw(ParserError("Ожидалась ')' после аргументов функции"))
                end
                _advance!(p)
            end
            return _apply_function(name, args)
        end
        #переменная
        if !haskey(p.env, name)
            throw(ParserError("Неизвестная переменная: $name"))
        end
        return p.env[name]
    end

    if _cur_op(p, "(")
        _advance!(p)
        val = _parse_expr!(p)
        if !_cur_op(p, ")")
            throw(ParserError("Ожидалась ')'"))
        end
        _advance!(p)
        return val
    end

    if _cur_op(p, "[")
        _advance!(p)
        return _parse_list_literal!(p)
    end

    throw(ParserError("Неожиданный токен: $(repr(tok.value))"))
end

function _parse_list_literal!(p::_ParserState)
    if _cur_op(p, "]")
        throw(ParserError("Пустой список недопустим"))
    end
    items = Any[]
    push!(items, _parse_expr!(p))
    while _cur_op(p, ",")
        _advance!(p)
        push!(items, _parse_expr!(p))
    end
    if !_cur_op(p, "]")
        throw(ParserError("Ожидалась ']'"))
    end
    _advance!(p)

    if all(x -> x isa Number, items)
        return Mat([Number[x for x in items]])
    end
    if all(x -> x isa Mat && x.rows == 1, items)
        rows = [x.data[1] for x in items]
        return Mat(rows)
    end
    throw(ParserError("Некорректный литерал матрицы (смешанные типы или размеры)"))
end