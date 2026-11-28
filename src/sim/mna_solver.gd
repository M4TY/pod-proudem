class_name MnaSolver
extends RefCounted
## Modified Nodal Analysis solver.


static func solve(c: Circuit) -> Solution:
	var branches: Array[Branch] = []
	var sources: Array[VoltageSource] = []
	for e in c.elements:
		branches.append_array(e.branches())
		sources.append_array(e.sources())

	# Collect terminals and map union-find roots (except ground) to indices.
	var terminals: Dictionary = {}
	for br in branches:
		terminals[br.a] = true
		terminals[br.b] = true
	for s in sources:
		terminals[s.pos] = true
		terminals[s.neg] = true
	for t in c.linked_terminals():
		terminals[t] = true
	var index: Dictionary = {}
	for t: String in terminals:
		var root := c.node_of(t)
		if root != SimConstants.EARTH and not index.has(root):
			index[root] = index.size()

	var n: int = index.size()
	var size: int = n + sources.size()
	var a: Array[PackedFloat64Array] = []
	for i in size:
		var row := PackedFloat64Array()
		row.resize(size)
		a.append(row)
	var rhs := PackedFloat64Array()
	rhs.resize(size)

	for i in n:
		a[i][i] += SimConstants.GMIN
	for br in branches:
		var g: float = 1.0 / maxf(br.resistance, SimConstants.MIN_R)
		var ia: int = index.get(c.node_of(br.a), -1)
		var ib: int = index.get(c.node_of(br.b), -1)
		if ia >= 0:
			a[ia][ia] += g
		if ib >= 0:
			a[ib][ib] += g
		if ia >= 0 and ib >= 0:
			a[ia][ib] -= g
			a[ib][ia] -= g
	for k in sources.size():
		var s := sources[k]
		var row: int = n + k
		var ip: int = index.get(c.node_of(s.pos), -1)
		var im: int = index.get(c.node_of(s.neg), -1)
		if ip >= 0:
			a[ip][row] += 1.0
			a[row][ip] += 1.0
		if im >= 0:
			a[im][row] -= 1.0
			a[row][im] -= 1.0
		rhs[row] = s.volts

	var x := LinearSolver.solve(a, rhs)
	var sol := Solution.new()
	if x.size() == size:
		sol.ok = true
		for t: String in terminals:
			var i: int = index.get(c.node_of(t), -1)
			sol._voltages[t] = x[i] if i >= 0 else 0.0
		for br in branches:
			var r: float = maxf(br.resistance, SimConstants.MIN_R)
			sol._currents[br.key] = (sol.voltage(br.a) - sol.voltage(br.b)) / r
		for k in sources.size():
			sol._currents[sources[k].key] = -x[n + k]
	for e in c.elements:
		e.on_solved(sol)
	return sol
