module MatrixCalculator

using Random: rand

include("exceptions.jl")
include("matrix.jl")
include("parser.jl")
include("evaluator.jl")
include("formatter.jl")

export MatrixError, ParserError, OperationError
export Mat, _clean, _fmt
export matmul, transpose_mat, minor, trace, determinant, inverse, rank_mat
export solve_gauss, solve_cramer, solve_inverse
export zeros_mat, ones_mat, identity_mat, random_mat
export is_square, is_zero, is_identity, is_symmetric
export data_copy, to_list, copy_mat
export get_row, get_col, get_diagonal
export ExpressionEvaluator, evaluate, reset!, format_result
export FUNCTIONS, ATTRIBUTES

end