extends "res://mods/unfplap/tests/support/suite.gd"
## The debug tail collapse: the modifier scales the chain root and restores it without moving a
## joint. The switch and the service ownership stay in the debug facade suite.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/debug/test_tail_hide.gd

const TAIL_HIDE := preload("res://mods/unfplap/debug/tail_hide.gd")


func run() -> void:
	var tail_skeleton := Skeleton3D.new()
	tail_skeleton.add_bone("mTail1")
	tail_skeleton.add_bone("mTail2")
	tail_skeleton.set_bone_parent(1, 0)
	root.add_child(tail_skeleton)
	var tail_modifier := TAIL_HIDE.TailHide.new()
	tail_modifier.bones = [&"mTail1", &"mTail2"]
	tail_skeleton.add_child(tail_modifier)
	var joint_0 := tail_skeleton.get_bone_pose(0).origin
	var joint_1 := tail_skeleton.get_bone_pose(1).origin
	tail_modifier.call("set_hiding", true)
	tail_modifier.call("_process_modification")
	check(near(tail_skeleton.get_bone_pose_scale(0).x, TAIL_HIDE.TailHide.HIDE_SCALE),
		"first tail bone collapses")
	check(near(tail_skeleton.get_bone_pose_scale(1).x, TAIL_HIDE.TailHide.HIDE_SCALE),
		"child tail bone collapses")
	check(tail_skeleton.get_bone_pose(0).origin.is_equal_approx(joint_0)
		and tail_skeleton.get_bone_pose(1).origin.is_equal_approx(joint_1),
		"collapsing the tail leaves both joints in place")
	tail_modifier.call("set_hiding", false)
	check(near(tail_skeleton.get_bone_pose_scale(0).x, 1.0), "first tail bone restores")
	check(near(tail_skeleton.get_bone_pose_scale(1).x, 1.0), "child tail bone restores")
	check(tail_skeleton.get_bone_pose(0).origin.is_equal_approx(joint_0)
		and tail_skeleton.get_bone_pose(1).origin.is_equal_approx(joint_1),
		"restoring the tail leaves both joints in place")
	tail_skeleton.free()
	finish()
