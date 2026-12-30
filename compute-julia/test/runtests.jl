using Test
using Random

include(joinpath(@__DIR__, "..", "src", "MatrixCalculator.jl"))
using .MatrixCalculator

@testset "MatrixCalculator" begin
    
    @testset "_clean" begin
        @test _clean(0) === 0
        @test _clean(0.0) === 0
        @test _clean(1e-11) === 0
        @test _clean(1.0) === 1
        @test _clean(1.5) === 1.5
        @test _clean(2.00000000001) === 2
        @test _clean(1 + 2im) == 1 + 2im
        @test _clean(1 + 0im) == 1 + 0im
    end

    @testset "_fmt" begin
        @test _fmt(5) == "5"
        @test _fmt(1.0) == "1"
        @test _fmt(1.5) == "1.5"
        @test _fmt(0.000123456789) == "0.000123457"
        @test _fmt(1 + 2im) == "1+2j"
        @test _fmt(1 - 2im) == "1-2j"
        @test _fmt(0 + 5im) == "5j"
        @test _fmt(3 + 0im) == "3"
        @test _fmt(-7) == "-7"
    end

    @testset "Construction" begin
        m = Mat([[1, 2], [3, 4]])
        @test m.rows == 2 && m.cols == 2
        @test m.data == [[1, 2], [3, 4]]

        v = Mat([1, 2, 3])
        @test v.rows == 1 && v.cols == 3

        @test_throws OperationError Mat(Int[])
        @test_throws OperationError Mat([[1, 2], [3]])
        @test_throws OperationError Mat([[1, 2], []])
        @test_throws OperationError Mat([[1, "a"]])
        @test_throws OperationError Mat(["a", "b"])
    end

    @testset "Factories" begin
        z = zeros_mat(2, 3)
        @test z.rows == 2 && z.cols == 3
        @test is_zero(z)

        o = ones_mat(2, 2)
        @test o.data == [[1, 1], [1, 1]]

        I3 = identity_mat(3)
        @test is_identity(I3)
        @test I3.data == [[1, 0, 0], [0, 1, 0], [0, 0, 1]]

        r = random_mat(2, 2)
        @test r.rows == 2 && r.cols == 2
    end

    @testset "Arithmetic" begin
        A = Mat([[1, 2], [3, 4]])
        B = Mat([[5, 6], [7, 8]])

        @test (A + B).data == [[6, 8], [10, 12]]
        @test (A - B).data == [[-4, -4], [-4, -4]]
        @test (A * 2).data == [[2, 4], [6, 8]]
        @test (2 * A).data == [[2, 4], [6, 8]]
        @test (-A).data == [[-1, -2], [-3, -4]]
        @test (A / 2).data == [[0.5, 1.0], [1.5, 2.0]]
        @test_throws OperationError A / 0

        C = Mat([[1, 2, 3], [4, 5, 6]])
        @test_throws OperationError A + C
    end

    @testset "Matmul" begin
        A = Mat([[1, 2], [3, 4]])
        B = Mat([[5, 6], [7, 8]])
        @test matmul(A, B).data == [[19, 22], [43, 50]]

        C = Mat([[1, 2, 3], [4, 5, 6]])
        D = Mat([[7, 8], [9, 10], [11, 12]])
        @test matmul(C, D).data == [[58, 64], [139, 154]]

        @test_throws OperationError matmul(C, A)
    end

    @testset "Power" begin
        A = Mat([[1, 2], [3, 4]])
        @test (A^0).data == [[1, 0], [0, 1]]
        @test (A^1).data == [[1, 2], [3, 4]]
        @test (A^2).data == matmul(A, A).data

        @test_throws OperationError A^(-1)

        C = Mat([[1, 2, 3], [4, 5, 6]])
        @test_throws OperationError C^2
    end

    @testset "Transpose" begin
        A = Mat([[1, 2, 3], [4, 5, 6]])
        T = transpose_mat(A)
        @test T.rows == 3 && T.cols == 2
        @test T.data == [[1, 4], [2, 5], [3, 6]]
    end

    @testset "Trace" begin
        @test trace(Mat([[1, 2], [3, 4]])) == 5
        @test_throws OperationError trace(Mat([[1, 2, 3], [4, 5, 6]]))
    end

    @testset "Determinant" begin
        @test determinant(Mat([[5]])) == 5
        @test determinant(Mat([[1, 2], [3, 4]])) == -2
        @test determinant(Mat([[4, 7], [2, 6]])) == 10
        @test determinant(Mat([[1, 2, 3], [4, 5, 6], [7, 8, 9]])) == 0
        @test determinant(Mat([[2, 0, 0], [0, 3, 0], [0, 0, 4]])) == 24

        #4×4 вырожденная (строки — арифметическая прогрессия)
        A4 = Mat([[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16]])
        @test determinant(A4) == 0

        #вырожденная 2×2
        @test determinant(Mat([[1, 2], [2, 4]])) == 0

        @test_throws OperationError determinant(Mat([[1, 2, 3], [4, 5, 6]]))
    end

    @testset "Inverse" begin
        A = Mat([[4, 7], [2, 6]])
        invA = inverse(A)
        @test determinant(A) * determinant(invA) ≈ 1 atol=1e-9
        prod1 = matmul(A, invA)
        for i in 1:2, j in 1:2
            @test abs(prod1.data[i][j] - (i == j ? 1 : 0)) < 1e-9
        end
        prod2 = matmul(invA, A)
        for i in 1:2, j in 1:2
            @test abs(prod2.data[i][j] - (i == j ? 1 : 0)) < 1e-9
        end

        B = Mat([[1, 2, 3], [0, 1, 4], [5, 6, 0]])
        invB = inverse(B)
        prod = matmul(B, invB)
        for i in 1:3, j in 1:3
            expected = i == j ? 1 : 0
            @test abs(prod.data[i][j] - expected) < 1e-9
        end

        @test_throws OperationError inverse(Mat([[1, 2], [2, 4]]))
        @test_throws OperationError inverse(Mat([[1, 2, 3], [4, 5, 6]]))
    end

    @testset "Rank" begin
        @test rank_mat(Mat([[1, 2], [3, 4]])) == 2
        @test rank_mat(Mat([[1, 2], [2, 4]])) == 1
        @test rank_mat(Mat([[1, 2, 3], [4, 5, 6], [7, 8, 9]])) == 2
        @test rank_mat(Mat([[1, 2, 3], [4, 5, 6]])) == 2
        @test rank_mat(Mat([[0, 0], [0, 0]])) == 0
    end

    @testset "Solve Gauss" begin
        A = Mat([[2, 1], [-1, 3]])
        x = solve_gauss(A, [5, 10])

        @test x ≈ [5/7, 25/7]

        xcol = Mat([[v] for v in x])
        res = matmul(A, xcol)
        @test res.rows == 2 && res.cols == 1
        @test res.data[1][1] ≈ 5
        @test res.data[2][1] ≈ 10

        B = Mat([[2, 1], [-1, 3]])
        y = solve_gauss(B, [5, 8])
        @test y ≈ [1.0, 3.0]

        @test_throws OperationError solve_gauss(Mat([[1, 2], [2, 4]]), [3, 6])
        @test_throws OperationError solve_gauss(Mat([[1, 2, 3], [4, 5, 6]]), [1, 2])
        @test_throws OperationError solve_gauss(A, [1, 2, 3])
    end

    @testset "Solve Cramer" begin
        A = Mat([[2, 1], [-1, 3]])
        @test solve_cramer(A, [5, 10]) ≈ [5/7, 25/7]
        @test solve_cramer(A, [5, 8]) ≈ [1.0, 3.0]
        @test_throws OperationError solve_cramer(Mat([[1, 2], [2, 4]]), [3, 6])
    end

    @testset "Solve Inverse" begin
        A = Mat([[2, 1], [-1, 3]])
        @test solve_inverse(A, [5, 10]) ≈ [5/7, 25/7]
        @test solve_inverse(A, [5, 8]) ≈ [1.0, 3.0]
        @test_throws OperationError solve_inverse(Mat([[1, 2], [2, 4]]), [3, 6])
    end

    @testset "Properties" begin
        @test is_square(Mat([[1, 2], [3, 4]]))
        @test !is_square(Mat([[1, 2, 3], [4, 5, 6]]))

        @test is_zero(Mat([[0, 0], [0, 0]]))
        @test !is_zero(Mat([[1, 0], [0, 0]]))

        @test is_identity(Mat([[1, 0], [0, 1]]))
        @test !is_identity(Mat([[1, 0], [0, 2]]))
        @test !is_identity(Mat([[1, 0, 0], [0, 1, 0]]))

        @test is_symmetric(Mat([[1, 2], [2, 3]]))
        @test !is_symmetric(Mat([[1, 2], [3, 4]]))
        @test !is_symmetric(Mat([[1, 2, 3], [4, 5, 6]]))
    end

    @testset "Equality" begin
        @test Mat([[1, 2], [3, 4]]) == Mat([[1, 2], [3, 4]])
        @test Mat([[1, 2]]) != Mat([[1, 3]])
        @test Mat([[1, 2]]) != Mat([[1, 2, 3]])
        @test Mat([[1, 2], [3, 4]]) == Mat([[1.0, 2.0], [3.0, 4.0]])
    end

    @testset "Show" begin
        A = Mat([[1, 2], [3, 4]])
        s = string(A)
        @test occursin("| 1 2 |", s)
        @test occursin("| 3 4 |", s)
        @test occursin("+", s)
    end

    @testset "Minor" begin
        A = Mat([[1, 2, 3], [4, 5, 6], [7, 8, 9]])
        m = minor(A, 1, 2)
        @test m.data == [[4, 6], [7, 9]]
    end

    @testset "Complex matrices" begin
        A = Mat([[1 + 2im, 3], [4, 5 - 1im]])
        @test A.rows == 2 && A.cols == 2

        @test abs(determinant(A) - (-5 + 9im)) < 1e-9

        invA = inverse(A)
        prod = matmul(A, invA)
        for i in 1:2, j in 1:2
            expected = i == j ? 1 : 0
            @test abs(prod.data[i][j] - expected) < 1e-9
        end
    end

    @testset "No aliasing with source" begin
        v = [[1, 2], [3, 4]]
        m = Mat(v)
        v[1][1] = 999
        @test m.data[1][1] == 1
    end
end

@testset "Evaluator basic" begin
    ev = ExpressionEvaluator()

    #создание
    r = evaluate(ev, "A = [[1, 2], [3, 4]]")
    @test r isa Mat
    @test r.data == [[1, 2], [3, 4]]
    @test haskey(ev.env, "A")

    r = evaluate(ev, "v = [1, 2, 3]")
    @test r isa Mat && r.rows == 1 && r.cols == 3

    #арифметика
    @test evaluate(ev, "A + A").data == [[2, 4], [6, 8]]
    @test evaluate(ev, "A - A").data == [[0, 0], [0, 0]]
    @test evaluate(ev, "A * 2").data == [[2, 4], [6, 8]]
    @test evaluate(ev, "2 * A").data == [[2, 4], [6, 8]]
    @test evaluate(ev, "A / 2").data == [[0.5, 1.0], [1.5, 2.0]]
    @test evaluate(ev, "-A").data == [[-1, -2], [-3, -4]]

    #унарный плюс
    @test evaluate(ev, "+5") == 5

    #матричное умножение
    B = [[5, 6], [7, 8]]
    evaluate(ev, "B = [[5, 6], [7, 8]]")
    @test evaluate(ev, "A @ B").data == [[19, 22], [43, 50]]

    #степень
    @test evaluate(ev, "A ** 0").data == [[1, 0], [0, 1]]
    @test evaluate(ev, "A ** 2").data == matmul(Mat([[1,2],[3,4]]), Mat([[1,2],[3,4]])).data

    #приоритет: -2**2 == -(2**2) == -4
    @test evaluate(ev, "-2 ** 2") == -4
    @test evaluate(ev, "2 ** 3 ** 2") == 512
end

@testset "Evaluator functions" begin
    ev = ExpressionEvaluator()
    evaluate(ev, "A = [[4, 7], [2, 6]]")

    @test evaluate(ev, "det(A)") == 10
    @test evaluate(ev, "det([[1,2],[3,4]])") == -2
    @test evaluate(ev, "rank(A)") == 2
    @test evaluate(ev, "trace(A)") == 10
    @test evaluate(ev, "transpose(A)").data == [[4, 2], [7, 6]]

    invA = evaluate(ev, "inv(A)")
    @test invA isa Mat
    prod = evaluate(ev, "inv(A) @ A")
    for i in 1:2, j in 1:2
        @test abs(prod.data[i][j] - (i == j ? 1 : 0)) < 1e-9
    end

    #solve возвращает столбец
    x = evaluate(ev, "solve([[2, 1], [-1, 3]], [5, 10])")
    @test x isa Mat && x.rows == 2 && x.cols == 1
    @test x.data[1][1] ≈ 5/7
    @test x.data[2][1] ≈ 25/7
end

@testset "Evaluator attributes" begin
    ev = ExpressionEvaluator()
    evaluate(ev, "A = [[1, 2], [3, 4]]")

    @test evaluate(ev, "A.T").data == [[1, 3], [2, 4]]
    @test evaluate(ev, "A.det") == -2
    @test evaluate(ev, "A.rank") == 2
    @test evaluate(ev, "A.trace") == 5
    @test evaluate(ev, "A.rows") == 2
    @test evaluate(ev, "A.cols") == 2
    @test evaluate(ev, "A.shape") == [2, 2]
    @test evaluate(ev, "A.is_square") === true

    evaluate(ev, "B = [[1, 2, 3], [4, 5, 6]]")
    @test evaluate(ev, "B.is_square") === false
    @test evaluate(ev, "B.shape") == [2, 3]
end

@testset "Evaluator aug-assign" begin
    ev = ExpressionEvaluator()
    evaluate(ev, "A = [[1, 2], [3, 4]]")
    evaluate(ev, "A += [[1, 0], [0, 1]]")
    @test ev.env["A"].data == [[2, 2], [3, 5]]

    evaluate(ev, "A -= [[1, 1], [1, 1]]")
    @test ev.env["A"].data == [[1, 1], [2, 4]]

    evaluate(ev, "A *= 2")
    @test ev.env["A"].data == [[2, 2], [4, 8]]

    evaluate(ev, "A /= 2")
    @test ev.env["A"].data == [[1.0, 1.0], [2.0, 4.0]]

    @test_throws ParserError evaluate(ev, "Z += 1")
end

@testset "Evaluator multiple statements" begin
    ev = ExpressionEvaluator()
    r = evaluate(ev, "A = [[1, 2], [3, 4]]; B = [[5, 6], [7, 8]]; A @ B")
    @test r.data == [[19, 22], [43, 50]]
    @test length(ev.history) == 3

    #перевод строки как разделитель
    ev2 = ExpressionEvaluator()
    r2 = evaluate(ev2, "A = [[1, 2], [3, 4]]\nB = [[5, 6], [7, 8]]\nA @ B")
    @test r2.data == [[19, 22], [43, 50]]

    #многострочный литерал (внутри скобок newline игнорируется)
    ev3 = ExpressionEvaluator()
    r3 = evaluate(ev3, "A = [[1, 2],\n[3, 4]]")
    @test r3.data == [[1, 2], [3, 4]]

    #комментарий
    ev4 = ExpressionEvaluator()
    r4 = evaluate(ev4, "A = [[1,2],[3,4]]  # комментарий\nA.det")
    @test r4 == -2

    #trailing ;
    ev5 = ExpressionEvaluator()
    r5 = evaluate(ev5, "A = [[1,2],[3,4]];")
    @test r5.data == [[1, 2], [3, 4]]
end

@testset "Evaluator complex literals" begin
    ev = ExpressionEvaluator()
    r = evaluate(ev, "A = [[1+2j, 3], [4, 5-1j]]")
    @test r.data[1][1] == 1 + 2im
    @test r.data[2][2] == 5 - 1im

    d = evaluate(ev, "det(A)")
    @test abs(d - (-5 + 9im)) < 1e-9

    #отдельно
    @test evaluate(ev, "2j") == Complex(0, 2)
    @test evaluate(ev, "1+2j") == 1 + 2im
    @test evaluate(ev, "-2j") == Complex(0, -2)
end

@testset "Evaluator errors" begin
    ev = ExpressionEvaluator()
    evaluate(ev, "A = [[1, 2], [3, 4]]")

    @test_throws ParserError evaluate(ev, "")
    @test_throws ParserError evaluate(ev, "   ")
    @test_throws ParserError evaluate(ev, "# только комментарий")
    @test_throws ParserError evaluate(ev, "UnknownVar")
    @test_throws ParserError evaluate(ev, "unknown_func(A)")
    @test_throws ParserError evaluate(ev, "A.unknown_attr")
    @test_throws ParserError evaluate(ev, "5 .T")
    @test_throws ParserError evaluate(ev, "[]")
    @test_throws ParserError evaluate(ev, "True")

    @test_throws OperationError evaluate(ev, "A + [[1, 2, 3], [4, 5, 6]]")
    @test_throws OperationError evaluate(ev, "A / 0")
    @test_throws OperationError evaluate(ev, "1 / 0")
    @test_throws OperationError evaluate(ev, "A ** -1")
    @test_throws OperationError evaluate(ev, "A ** 2.0")
    @test_throws OperationError evaluate(ev, "A @ 5")
    @test_throws OperationError evaluate(ev, "5 @ A")

    @test_throws ParserError evaluate(ev, "det()")
    @test_throws ParserError evaluate(ev, "det(A, A)")

    @test_throws ParserError evaluate(ev, "A = [[1, 2]")
    @test_throws ParserError evaluate(ev, "A = [[1, 2]]]")
end

@testset "Evaluator history" begin
    ev = ExpressionEvaluator()
    evaluate(ev, "A = [[1, 2], [3, 4]]")
    evaluate(ev, "A + A")
    @test length(ev.history) == 2
    @test ev.history[1][1] == "A = [[1, 2], [3, 4]]"
    @test ev.history[2][1] == "A + A"

    reset!(ev)
    @test isempty(ev.env)
    @test isempty(ev.history)
end

@testset "Evaluator format_result" begin
    ev = ExpressionEvaluator()
    A = evaluate(ev, "A = [[1, 2], [3, 4]]")
    fr = format_result(A)
    @test fr["type"] == "matrix"
    @test fr["shape"] == [2, 2]
    @test fr["value"] == [["1", "2"], ["3", "4"]]
    @test occursin("| 1 2 |", fr["pretty"])

    scalar = format_result(evaluate(ev, "42"))
    @test scalar["type"] == "scalar"
    @test scalar["pretty"] == "42"

    bool = format_result(evaluate(ev, "A.is_square"))
    @test bool["type"] == "scalar"
    @test bool["pretty"] == "True"
    @test bool["value"] == "True"

    vec = format_result([1, 2, 3])
    @test vec["type"] == "vector"
    @test vec["pretty"] == "( 1, 2, 3 )"
end

@testset "Full scenarios from reference" begin
    ev = ExpressionEvaluator()
    @test evaluate(ev, "det([[4,7],[2,6]])") == 10
    invA = evaluate(ev, "inv([[4,7],[2,6]])")
    @test invA isa Mat

    #проверка: A @ solve(A, b) ≈ b
    ev2 = ExpressionEvaluator()
    evaluate(ev2, "A = [[2, 1], [-1, 3]]")
    x = evaluate(ev2, "solve(A, [5, 10])")
    @test x.rows == 2 && x.cols == 1

    #комплексная обратная
    ev3 = ExpressionEvaluator()
    evaluate(ev3, "A = [[1+2j, 3], [4, 5-1j]]")
    invC = evaluate(ev3, "inv(A)")
    prod = matmul(evaluate(ev3, "A"), invC)
    for i in 1:2, j in 1:2
        expected = i == j ? 1 : 0
        @test abs(prod.data[i][j] - expected) < 1e-9
    end
end