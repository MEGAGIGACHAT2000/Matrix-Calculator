mutable struct ExpressionEvaluator
    env::Dict{String, Any}
    history::Vector{Tuple{String, Any}}
end

ExpressionEvaluator() = ExpressionEvaluator(
    Dict{String, Any}(),
    Tuple{String, Any}[],
)

function reset!(e::ExpressionEvaluator)
    empty!(e.env)
    empty!(e.history)
    return nothing
end

function evaluate(e::ExpressionEvaluator, source::AbstractString)
    src = String(source)
    if isempty(strip(src))
        throw(ParserError("Пустое выражение"))
    end
    tokens = tokenize(src)
    push!(tokens, Token(:EOF, nothing, length(src) + 1, length(src) + 1))
    p = _ParserState(tokens, 1, src, e.env, e.history)
    return _parse_program!(p)
end