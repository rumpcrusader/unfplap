extends RefCounted
## The post-act part's own record: the tail/aftercare decision. The beat node is `aftercare/beat.gd`;
## the held afterglow row is `afterglow_presentation.gd`.


## The post-act decision: the tail tuck after a partner stop, or the earned aftercare beat.
class PostAct extends RefCounted:
	## After a partner stop she keeps her tail tucked and gets no aftercare beat.
	var tail_tuck := false
	## The aftercare body language: a healthy summary, or a satisfied meter over her threshold.
	var body_language := false
	var stopped := false
	var satisfied := 0.0
	var aftercare_min := 0.0
	## Whether the act graded a summary the post-act face may read.
	var has_summary := false
