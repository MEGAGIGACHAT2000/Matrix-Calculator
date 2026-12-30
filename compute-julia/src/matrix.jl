#утилиты

_is_number(x) = x isa Number && !(x isa Bool)

function _clean(v, eps::Float64 = 1e-10)
    if v isa Complex
        return v
    end
    if abs(v) < eps
        return 0
    end
    if v isa AbstractFloat && abs(v - round(v)) < eps
        return Int(round(v))
    end
    return v
end

function _fmt(v)::String
    if v isa Complex
        re, im = real(v), imag(v)
        if abs(im) < 1e-12
            return _fmt(re)
        end
        if abs(re) < 1e-12
            return string(_fmt(im), "j")
        end
        sign = im >= 0 ? "+" : "-"
        return string(_fmt(re), sign, _fmt(abs(im)), "j")
    end
    if v isa AbstractFloat
        if v == 0
            return "0"
        end
        if isinteger(v) && abs(v) <= 9.0e18
            return string(Int(v))
        end
        s = string(round(v, sigdigits=6))
        return replace(s, r"\.0$" => "")
    end
    return string(v)
end

#структура
mutable struct Mat
    data::Vector{Vector{Number}}
    rows::Int
    cols::Int

    function Mat(data::AbstractVector{<:AbstractVector}, rows::Int, cols::Int)
        d = [Number[el for el in row] for row in data]
        new(d, rows, cols)
    end
end

function Mat(data::AbstractVector)
    isempty(data) && throw(OperationError("Матрица не может быть пустой"))

    if data[1] isa AbstractVector
        for (i, el) in enumerate(data)
            el isa AbstractVector ||
                throw(OperationError("Некорректный литерал матрицы: элемент $i не вектор"))
        end
        l = length(data[1])
        if any(length(row) != l for row in data)
            throw(OperationError("Строки разной длины: $(length.(data))"))
        end
        l == 0 && throw(OperationError("Строки не могут быть пустыми"))

        for (i, row) in enumerate(data), (j, val) in enumerate(row)
            _is_number(val) ||
                throw(OperationError("Элемент [$i][$j]=$val не число"))
        end
        rows = [Number[el for el in row] for row in data]
        return Mat(rows, length(rows), length(rows[1]))
    else
        for (j, val) in enumerate(data)
            _is_number(val) ||
                throw(OperationError("Элемент [1][$j]=$val не число"))
        end
        row = Number[el for el in data]
        return Mat([row], 1, length(row))
    end
end

Mat(m::Base.Matrix) = Mat([collect(row) for row in eachrow(m)])

#свойства и проверки

is_square(m::Mat) = m.rows == m.cols
is_zero(m::Mat)   = all(v == 0 for row in m.data for v in row)

function is_identity(m::Mat)
    is_square(m) || return false
    for i in 1:m.rows, j in 1:m.cols
        m.data[i][j] == (i == j ? 1 : 0) || return false
    end
    return true
end

function is_symmetric(m::Mat)
    is_square(m) || return false
    for i in 1:m.rows, j in (i+1):m.cols
        m.data[i][j] == m.data[j][i] || return false
    end
    return true
end

#вывод

function Base.show(io::IO, m::Mat)
    isempty(m.data) && (print(io, "Mat([])"); return)
    strs = [[_fmt(v) for v in row] for row in m.data]
    w = maximum(length(s) for row in strs for s in row)
    lines = ["| " * join([lpad(s, w) for s in row], " ") * " |" for row in strs]
    total = length(lines[1])
    border = "+" * "-"^(total - 2) * "+"
    print(io, border, "\n")
    print(io, join(lines, "\n"))
    print(io, "\n", border)
end

Base.show(io::IO, ::MIME"text/plain", m::Mat) = show(io, m)

#равенство

function Base.:(==)(a::Mat, b::Mat)
    (a.rows == b.rows && a.cols == b.cols) || return false
    for i in 1:a.rows, j in 1:a.cols
        a.data[i][j] == b.data[i][j] || return false
    end
    return true
end

#доступ к элементам

function get_row(m::Mat, i::Int)
    1 <= i <= m.rows || throw(OperationError("Строка $i вне [1,$(m.rows)]"))
    return m.data[i][:]
end

function get_col(m::Mat, j::Int)
    1 <= j <= m.cols || throw(OperationError("Столбец $j вне [1,$(m.cols)]"))
    return [m.data[i][j] for i in 1:m.rows]
end

function get_diagonal(m::Mat)
    n = min(m.rows, m.cols)
    return [m.data[i][i] for i in 1:n]
end

data_copy(m::Mat) = [row[:] for row in m.data]
to_list(m::Mat)   = [row[:] for row in m.data]
copy_mat(m::Mat)  = Mat([row[:] for row in m.data], m.rows, m.cols)

#арифметика

function _check_same(a::Mat, b::Mat, op::String)
    if (a.rows, a.cols) != (b.rows, b.cols)
        throw(OperationError(
            "Размеры не совпадают: $(a.rows)×$(a.cols) $op $(b.rows)×$(b.cols)"))
    end
end

function Base.:+(a::Mat, b::Mat)
    _check_same(a, b, "+")
    data = [Number[a.data[i][j] + b.data[i][j] for j in 1:a.cols] for i in 1:a.rows]
    return Mat(data, a.rows, a.cols)
end

function Base.:-(a::Mat, b::Mat)
    _check_same(a, b, "-")
    data = [Number[a.data[i][j] - b.data[i][j] for j in 1:a.cols] for i in 1:a.rows]
    return Mat(data, a.rows, a.cols)
end

function Base.:-(a::Mat)
    data = [Number[-v for v in row] for row in a.data]
    return Mat(data, a.rows, a.cols)
end

function Base.:*(a::Mat, k::Number)
    data = [Number[v * k for v in row] for row in a.data]
    return Mat(data, a.rows, a.cols)
end

Base.:*(k::Number, a::Mat) = a * k

function Base.:/(a::Mat, k::Number)
    k == 0 && throw(OperationError("Деление на ноль"))
    data = [Number[v / k for v in row] for row in a.data]
    return Mat(data, a.rows, a.cols)
end

function matmul(a::Mat, b::Mat)
    a.cols != b.rows && throw(OperationError(
        "Несовместимые размеры для @: $(a.rows)×$(a.cols) и $(b.rows)×$(b.cols)"))
    n, m, p = a.rows, a.cols, b.cols
    result = [Number[0 for _ in 1:p] for _ in 1:n]
    for i in 1:n
        for k in 1:m
            aik = a.data[i][k]
            if aik == 0
                continue
            end
            for j in 1:p
                result[i][j] = result[i][j] + aik * b.data[k][j]
            end
        end
    end
    return Mat(result, n, p)
end

function Base.:^(a::Mat, n::Integer)
    is_square(a) || throw(OperationError("Возведение в степень - только для квадратных"))
    n < 0 && throw(OperationError("Степень должна быть неотрицательным целым"))
    result = identity_mat(a.rows)
    base = copy_mat(a)
    while n > 0
        if (n & 1) == 1
            result = matmul(result, base)
        end
        base = matmul(base, base)
        n >>= 1
    end
    return result
end

Base.inv(::Mat) = throw(OperationError("Степень должна быть неотрицательным целым"))

#линейная алгебра

function transpose_mat(m::Mat)
    data = [Number[m.data[i][j] for i in 1:m.rows] for j in 1:m.cols]
    return Mat(data, m.cols, m.rows)
end

function minor(m::Mat, i::Int, j::Int)
    data = [Number[m.data[r][c] for c in 1:m.cols if c != j]
            for r in 1:m.rows if r != i]
    return Mat(data, m.rows - 1, m.cols - 1)
end

function trace(m::Mat)
    is_square(m) || throw(OperationError("След только для квадратных"))
    s = sum(m.data[i][i] for i in 1:m.rows)
    return _clean(s)
end

function determinant(m::Mat)
    is_square(m) || throw(OperationError("Определитель только для квадратных матриц"))
    n = m.rows
    if n == 1
        return _clean(m.data[1][1])
    end
    if n == 2
        a, b = m.data[1][1], m.data[1][2]
        c, d = m.data[2][1], m.data[2][2]
        return _clean(a * d - b * c)
    end
    if n == 3
        a, b, c = m.data[1][1], m.data[1][2], m.data[1][3]
        d, e, f = m.data[2][1], m.data[2][2], m.data[2][3]
        g, h, ii = m.data[3][1], m.data[3][2], m.data[3][3]
        return _clean(
            a * (e * ii - f * h) -
            b * (d * ii - f * g) +
            c * (d * h - e * g)
        )
    end

    mat = [Vector{Number}(m.data[i]) for i in 1:n]
    det = 1
    for i in 1:n
        pivot = i
        max_val = abs(mat[i][i])
        for r in (i+1):n
            v = abs(mat[r][i])
            if v > max_val
                max_val = v
                pivot = r
            end
        end
        if abs(mat[pivot][i]) < 1e-12
            return 0
        end
        if pivot != i
            mat[i], mat[pivot] = mat[pivot], mat[i]
            det = -det
        end
        det = det * mat[i][i]
        for k in (i+1):n
            f = mat[k][i] / mat[i][i]
            for j in i:n
                mat[k][j] = mat[k][j] - f * mat[i][j]
            end
        end
    end
    return _clean(det)
end

function inverse(m::Mat)
    is_square(m) || throw(OperationError("Обратная только для квадратных"))
    n = m.rows
    aug = Vector{Vector{Number}}(undef, n)
    for i in 1:n
        row = Vector{Number}(undef, 2n)
        for j in 1:n
            row[j] = m.data[i][j]
            row[n + j] = (i == j ? 1 : 0)
        end
        aug[i] = row
    end

    for i in 1:n
        pivot = i
        max_val = abs(aug[i][i])
        for r in (i+1):n
            v = abs(aug[r][i])
            if v > max_val
                max_val = v
                pivot = r
            end
        end
        if abs(aug[pivot][i]) < 1e-12
            throw(OperationError("Матрица вырождена — обратной нет"))
        end
        if pivot != i
            aug[i], aug[pivot] = aug[pivot], aug[i]
        end
        lead = aug[i][i]
        for j in 1:(2n)
            aug[i][j] = aug[i][j] / lead
        end
        for k in 1:n
            if k == i
                continue
            end
            f = aug[k][i]
            if f != 0
                for j in 1:(2n)
                    aug[k][j] = aug[k][j] - f * aug[i][j]
                end
            end
        end
    end

    inv_data = Vector{Vector{Number}}(undef, n)
    for i in 1:n
        row = Vector{Number}(undef, n)
        for j in 1:n
            row[j] = _clean(aug[i][n + j])
        end
        inv_data[i] = row
    end
    return Mat(inv_data, n, n)
end

function rank_mat(m::Mat)
    mat = [Vector{Number}(m.data[i]) for i in 1:m.rows]
    n_rows, n_cols = m.rows, m.cols
    r = 0
    for col in 1:n_cols
        pivot = 0
        for i in (r+1):n_rows
            if abs(mat[i][col]) > 1e-10
                pivot = i
                break
            end
        end
        if pivot == 0
            continue
        end
        mat[r+1], mat[pivot] = mat[pivot], mat[r+1]
        lead = mat[r+1][col]
        for j in 1:n_cols
            mat[r+1][j] = mat[r+1][j] / lead
        end
        for i in 1:n_rows
            if i != r+1 && abs(mat[i][col]) > 1e-10
                f = mat[i][col]
                for j in 1:n_cols
                    mat[i][j] = mat[i][j] - f * mat[r+1][j]
                end
            end
        end
        r += 1
        if r == n_rows
            break
        end
    end
    return r
end

#решение систем линейных уравнений

function _to_vector(b, n::Int)::Vector
    if b isa Mat
        if b.rows == 1
            vec = b.data[1]
        elseif b.cols == 1
            vec = [row[1] for row in b.data]
        else
            throw(OperationError("Вектор b должен быть строкой или столбцом"))
        end
    else
        vec = collect(b)
    end
    length(vec) != n && throw(OperationError(
        "Размер b ($(length(vec))) не совпадает с A ($n)"))
    return vec
end

function solve_gauss(A::Mat, b)
    is_square(A) || throw(OperationError("Метод Гаусса требует квадратной матрицы"))
    n = A.rows
    bvec = _to_vector(b, n)
    aug = Vector{Vector{Number}}(undef, n)
    for i in 1:n
        row = Vector{Number}(undef, n + 1)
        for j in 1:n
            row[j] = A.data[i][j]
        end
        row[n + 1] = bvec[i]
        aug[i] = row
    end

    for i in 1:n
        pivot = i
        max_val = abs(aug[i][i])
        for r in (i+1):n
            v = abs(aug[r][i])
            if v > max_val
                max_val = v
                pivot = r
            end
        end
        if abs(aug[pivot][i]) < 1e-12
            throw(OperationError("Система не имеет единственного решения"))
        end
        if pivot != i
            aug[i], aug[pivot] = aug[pivot], aug[i]
        end
        for k in (i+1):n
            f = aug[k][i] / aug[i][i]
            for j in i:(n+1)
                aug[k][j] = aug[k][j] - f * aug[i][j]
            end
        end
    end

    x = Vector{Number}(undef, n)
    for i in n:-1:1
        s = aug[i][n+1]
        for j in (i+1):n
            s = s - aug[i][j] * x[j]
        end
        x[i] = _clean(s / aug[i][i])
    end
    return x
end

function solve_cramer(A::Mat, b)
    is_square(A) || throw(OperationError("Метод Крамера только для квадратных"))
    n = A.rows
    bvec = _to_vector(b, n)
    detA = determinant(A)
    abs(detA) < 1e-12 && throw(OperationError("det(A) = 0, метод Крамера неприменим"))
    x = Number[]
    for j in 1:n
        Aj = copy_mat(A)
        for i in 1:n
            Aj.data[i][j] = bvec[i]
        end
        push!(x, _clean(determinant(Aj) / detA))
    end
    return x
end

function solve_inverse(A::Mat, b)
    n = A.rows
    bvec = _to_vector(b, n)
    inv = inverse(A)
    b_mat = Mat([Number[v] for v in bvec], n, 1)
    res = matmul(inv, b_mat)
    return Number[_clean(res.data[i][1]) for i in 1:res.rows]
end

#фабрики

function zeros_mat(rows::Int, cols::Int)
    data = [Number[0 for _ in 1:cols] for _ in 1:rows]
    return Mat(data, rows, cols)
end

function ones_mat(rows::Int, cols::Int)
    data = [Number[1 for _ in 1:cols] for _ in 1:rows]
    return Mat(data, rows, cols)
end

function identity_mat(sz::Int)
    data = [Number[i == j ? 1 : 0 for j in 1:sz] for i in 1:sz]
    return Mat(data, sz, sz)
end

function random_mat(rows::Int, cols::Int; lo::Int = -9, hi::Int = 9)
    data = [Number[rand(lo:hi) for _ in 1:cols] for _ in 1:rows]
    return Mat(data, rows, cols)
end