extends Node
## ObjPool — pool genérico de nós por tipo (autoload).
## Chunks pedem obstáculos/moedas/decorações via obtain(tipo, pai);
## nós reciclados ficam ocultos na árvore até o próximo obtain().
## O tipo é gravado como meta no nó quando ele é criado.

var _builders := {}
var _free := {}


func register(type: String, builder: Callable) -> void:
	_builders[type] = builder
	if not _free.has(type):
		_free[type] = []


func clear_all() -> void:
	for type in _free:
		_free[type].clear()


## Devolve um nó do tipo informado, recriando-o se o pool estiver vazio.
## O nó é (re)parentizado em `parent`.
func obtain(type: String, parent: Node) -> Node3D:
	var arr: Array = _free.get(type, [])
	var n: Node3D = null
	while arr.size() > 0:
		var cand = arr.pop_back() # sem tipo: pode ser instância liberada (reload)
		if not is_instance_valid(cand) or cand.is_queued_for_deletion():
			continue
		n = cand
		break
	if n == null:
		var builder: Callable = _builders.get(type)
		if builder == null:
			push_error("ObjPool: nenhum builder registrado para '%s'" % type)
			return null
		n = builder.call()
		n.set_meta("pool_type", type)
	if n.get_parent() != parent:
		# nó pode estar guardado em outro chunk: remove antes de reparentizar
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		parent.add_child(n)
	n.visible = true
	if n.has_method("on_obtain"):
		n.call("on_obtain")
	return n


## Esconde o nó e o devolve ao pool (mantém-na na árvore, ocioso).
## on_release() desliga a física do nó (areas não podem continuar
## disparando enquanto está guardado no pool).
func release(node: Node3D) -> void:
	if node == null:
		return
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if not node.visible:
		return  # já está no pool
	node.visible = false
	if node.has_method("on_release"):
		node.call("on_release")
	var type := String(node.get_meta("pool_type", ""))
	if type == "":
		return
	if not _free.has(type):
		_free[type] = []
	_free[type].append(node)