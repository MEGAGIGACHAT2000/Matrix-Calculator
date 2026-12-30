function format_result(result)
    if result isa Mat
        return Dict{String, Any}(
            "type"   => "matrix",
            "shape"  => [result.rows, result.cols],
            "value"  => [[_fmt(v) for v in row] for row in result.data],
            "pretty" => string(result),
        )
    elseif result isa AbstractVector
        return Dict{String, Any}(
            "type"   => "vector",
            "value"  => [_fmt(x) for x in result],
            "pretty" => "( " * join([_fmt(x) for x in result], ", ") * " )",
        )
    elseif result isa Bool
        return Dict{String, Any}(
            "type"   => "scalar",
            "value"  => result ? "True" : "False",
            "pretty" => result ? "True" : "False",
        )
    elseif result isa Number
        return Dict{String, Any}(
            "type"   => "scalar",
            "value"  => _fmt(result),
            "pretty" => _fmt(result),
        )
    else
        return Dict{String, Any}(
            "type"   => "raw",
            "value"  => string(result),
            "pretty" => string(result),
        )
    end
end