abstract type MatrixError <: Exception end

struct ParserError <: MatrixError 
    msg::String
end

struct OperationError <: MatrixError
    msg::String
end

Base.showerror(io::IO, e::ParserError) = print(io, "ParserError: ", e.msg)
Base.showerror(io::IO, e::OperationError) = print(io, "OperationError: ", e.msg)