extends RefCounted

# 对照源服的任务限定掉落。pending 预留已经签发、尚未入包的数量。
static func drop_quantity(rule: Dictionary, quest_active: bool, contributed: bool,
		inventory_count: int, pending: int, roll: float) -> int:
	if not quest_active or not contributed or roll < 0.0 or roll > float(rule.rate):
		return 0
	return mini(int(rule.quantity), maxi(0, int(rule.required) - inventory_count - pending))


static func consume_on_delivery(rule: Dictionary, inventory: Dictionary) -> bool:
	var item_id := "I_%08d" % int(rule.destroy_item)
	if int(inventory.get(item_id, 0)) < int(rule.required):
		return false
	# 源任务的 destroy_item 会销毁同 ID 的所有现存堆叠。
	inventory.erase(item_id)
	return true
