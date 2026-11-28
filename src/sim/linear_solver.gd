class_name LinearSolver
extends RefCounted
## Dense linear solver: Gaussian elimination with partial pivoting.

const PIVOT_EPS: float = 1e-15


## Solves A·x = b. Inputs are not modified. Returns an empty array if A is singular.
static func solve(a: Array[PackedFloat64Array], b: PackedFloat64Array) -> PackedFloat64Array:
	var n: int = b.size()
	var m: Array[PackedFloat64Array] = []
	for i in n:
		m.append(a[i].duplicate())
	var rhs: PackedFloat64Array = b.duplicate()

	for col in n:
		var pivot_row: int = col
		var pivot_abs: float = absf(m[col][col])
		for r in range(col + 1, n):
			var v: float = absf(m[r][col])
			if v > pivot_abs:
				pivot_abs = v
				pivot_row = r
		if not (pivot_abs >= PIVOT_EPS):  # also catches NaN
			return PackedFloat64Array()
		if pivot_row != col:
			var tmp_row: PackedFloat64Array = m[col]
			m[col] = m[pivot_row]
			m[pivot_row] = tmp_row
			var tmp_b: float = rhs[col]
			rhs[col] = rhs[pivot_row]
			rhs[pivot_row] = tmp_b
		var prow: PackedFloat64Array = m[col]
		for r in range(col + 1, n):
			var row: PackedFloat64Array = m[r]
			var f: float = row[col] / prow[col]
			if f == 0.0:
				continue
			for c in range(col, n):
				row[c] -= f * prow[c]
			rhs[r] -= f * rhs[col]
			m[r] = row

	var x := PackedFloat64Array()
	x.resize(n)
	for i in range(n - 1, -1, -1):
		var s: float = rhs[i]
		for c in range(i + 1, n):
			s -= m[i][c] * x[c]
		x[i] = s / m[i][i]
	return x
