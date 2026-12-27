extends RefCounted
const Motion=preload("res://editor/MotionPath.gd")
const C = preload("res://editor/Candidates.gd")
const SCHEMA := "camera-cut-editor/2"
const LEGACY_SCHEMA := "camera-cut-editor/1"
const Actors = preload("res://editor/ActorLayout.gd")
const Presets = preload("res://editor/CompositionPresets.gd")
var data: Dictionary
var next_target := 1
var next_cut := 1

func _init(map_id: String, revision: String) -> void:
	data = {"schema": SCHEMA, "map_id": map_id, "map_revision": revision, "targets": [], "cuts": [], "actors": []}

func mark(point: Vector3, direction: Vector2, focus_only: bool = false) -> Dictionary:
	var heading := Vector2(0,-1) if focus_only else direction.normalized()
	var target := {"id": "t%d" % next_target, "point": C.array3(point), "direction": [heading.x, heading.y]}
	if focus_only: target.focus_only = true
	next_target += 1
	data.targets.append(target)
	return target

func adopt(candidate: Dictionary) -> Dictionary:
	if not candidate.get("ok", false):
		return {}
	var cut := candidate.duplicate(true)
	cut.id = "c%d" % next_cut
	next_cut += 1
	cut.erase("ok")
	cut.erase("reason")
	data.cuts.append(cut)
	return cut

func move_cut(index: int, step: int) -> int:
	var dest := index + step
	if index < 0 or index >= data.cuts.size() or dest < 0 or dest >= data.cuts.size():
		return index
	var cut: Dictionary = data.cuts.pop_at(index)
	data.cuts.insert(dest, cut)
	return dest

static func number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= 100000

static func vector(value: Variant, count: int) -> bool:
	if not value is Array or value.size() != count:
		return false
	for item in value:
		if not number(item):
			return false
	return true

# Unicode 16.0.0 nonprintable intervals, generated from Python str.isprintable.
const NONPRINTABLE := [Vector2i(0,31),Vector2i(127,160),Vector2i(173,173),Vector2i(888,889),Vector2i(896,899),Vector2i(907,907),Vector2i(909,909),Vector2i(930,930),Vector2i(1328,1328),Vector2i(1367,1368),Vector2i(1419,1420),Vector2i(1424,1424),Vector2i(1480,1487),Vector2i(1515,1518),Vector2i(1525,1541),Vector2i(1564,1564),Vector2i(1757,1757),Vector2i(1806,1807),Vector2i(1867,1868),Vector2i(1970,1983),Vector2i(2043,2044),Vector2i(2094,2095),Vector2i(2111,2111),Vector2i(2140,2141),Vector2i(2143,2143),Vector2i(2155,2159),Vector2i(2191,2198),Vector2i(2274,2274),Vector2i(2436,2436),Vector2i(2445,2446),Vector2i(2449,2450),Vector2i(2473,2473),Vector2i(2481,2481),Vector2i(2483,2485),Vector2i(2490,2491),Vector2i(2501,2502),Vector2i(2505,2506),Vector2i(2511,2518),Vector2i(2520,2523),Vector2i(2526,2526),Vector2i(2532,2533),Vector2i(2559,2560),Vector2i(2564,2564),Vector2i(2571,2574),Vector2i(2577,2578),Vector2i(2601,2601),Vector2i(2609,2609),Vector2i(2612,2612),Vector2i(2615,2615),Vector2i(2618,2619),Vector2i(2621,2621),Vector2i(2627,2630),Vector2i(2633,2634),Vector2i(2638,2640),Vector2i(2642,2648),Vector2i(2653,2653),Vector2i(2655,2661),Vector2i(2679,2688),Vector2i(2692,2692),Vector2i(2702,2702),Vector2i(2706,2706),Vector2i(2729,2729),Vector2i(2737,2737),Vector2i(2740,2740),Vector2i(2746,2747),Vector2i(2758,2758),Vector2i(2762,2762),Vector2i(2766,2767),Vector2i(2769,2783),Vector2i(2788,2789),Vector2i(2802,2808),Vector2i(2816,2816),Vector2i(2820,2820),Vector2i(2829,2830),Vector2i(2833,2834),Vector2i(2857,2857),Vector2i(2865,2865),Vector2i(2868,2868),Vector2i(2874,2875),Vector2i(2885,2886),Vector2i(2889,2890),Vector2i(2894,2900),Vector2i(2904,2907),Vector2i(2910,2910),Vector2i(2916,2917),Vector2i(2936,2945),Vector2i(2948,2948),Vector2i(2955,2957),Vector2i(2961,2961),Vector2i(2966,2968),Vector2i(2971,2971),Vector2i(2973,2973),Vector2i(2976,2978),Vector2i(2981,2983),Vector2i(2987,2989),Vector2i(3002,3005),Vector2i(3011,3013),Vector2i(3017,3017),Vector2i(3022,3023),Vector2i(3025,3030),Vector2i(3032,3045),Vector2i(3067,3071),Vector2i(3085,3085),Vector2i(3089,3089),Vector2i(3113,3113),Vector2i(3130,3131),Vector2i(3141,3141),Vector2i(3145,3145),Vector2i(3150,3156),Vector2i(3159,3159),Vector2i(3163,3164),Vector2i(3166,3167),Vector2i(3172,3173),Vector2i(3184,3190),Vector2i(3213,3213),Vector2i(3217,3217),Vector2i(3241,3241),Vector2i(3252,3252),Vector2i(3258,3259),Vector2i(3269,3269),Vector2i(3273,3273),Vector2i(3278,3284),Vector2i(3287,3292),Vector2i(3295,3295),Vector2i(3300,3301),Vector2i(3312,3312),Vector2i(3316,3327),Vector2i(3341,3341),Vector2i(3345,3345),Vector2i(3397,3397),Vector2i(3401,3401),Vector2i(3408,3411),Vector2i(3428,3429),Vector2i(3456,3456),Vector2i(3460,3460),Vector2i(3479,3481),Vector2i(3506,3506),Vector2i(3516,3516),Vector2i(3518,3519),Vector2i(3527,3529),Vector2i(3531,3534),Vector2i(3541,3541),Vector2i(3543,3543),Vector2i(3552,3557),Vector2i(3568,3569),Vector2i(3573,3584),Vector2i(3643,3646),Vector2i(3676,3712),Vector2i(3715,3715),Vector2i(3717,3717),Vector2i(3723,3723),Vector2i(3748,3748),Vector2i(3750,3750),Vector2i(3774,3775),Vector2i(3781,3781),Vector2i(3783,3783),Vector2i(3791,3791),Vector2i(3802,3803),Vector2i(3808,3839),Vector2i(3912,3912),Vector2i(3949,3952),Vector2i(3992,3992),Vector2i(4029,4029),Vector2i(4045,4045),Vector2i(4059,4095),Vector2i(4294,4294),Vector2i(4296,4300),Vector2i(4302,4303),Vector2i(4681,4681),Vector2i(4686,4687),Vector2i(4695,4695),Vector2i(4697,4697),Vector2i(4702,4703),Vector2i(4745,4745),Vector2i(4750,4751),Vector2i(4785,4785),Vector2i(4790,4791),Vector2i(4799,4799),Vector2i(4801,4801),Vector2i(4806,4807),Vector2i(4823,4823),Vector2i(4881,4881),Vector2i(4886,4887),Vector2i(4955,4956),Vector2i(4989,4991),Vector2i(5018,5023),Vector2i(5110,5111),Vector2i(5118,5119),Vector2i(5760,5760),Vector2i(5789,5791),Vector2i(5881,5887),Vector2i(5910,5918),Vector2i(5943,5951),Vector2i(5972,5983),Vector2i(5997,5997),Vector2i(6001,6001),Vector2i(6004,6015),Vector2i(6110,6111),Vector2i(6122,6127),Vector2i(6138,6143),Vector2i(6158,6158),Vector2i(6170,6175),Vector2i(6265,6271),Vector2i(6315,6319),Vector2i(6390,6399),Vector2i(6431,6431),Vector2i(6444,6447),Vector2i(6460,6463),Vector2i(6465,6467),Vector2i(6510,6511),Vector2i(6517,6527),Vector2i(6572,6575),Vector2i(6602,6607),Vector2i(6619,6621),Vector2i(6684,6685),Vector2i(6751,6751),Vector2i(6781,6782),Vector2i(6794,6799),Vector2i(6810,6815),Vector2i(6830,6831),Vector2i(6863,6911),Vector2i(6989,6989),Vector2i(7156,7163),Vector2i(7224,7226),Vector2i(7242,7244),Vector2i(7307,7311),Vector2i(7355,7356),Vector2i(7368,7375),Vector2i(7419,7423),Vector2i(7958,7959),Vector2i(7966,7967),Vector2i(8006,8007),Vector2i(8014,8015),Vector2i(8024,8024),Vector2i(8026,8026),Vector2i(8028,8028),Vector2i(8030,8030),Vector2i(8062,8063),Vector2i(8117,8117),Vector2i(8133,8133),Vector2i(8148,8149),Vector2i(8156,8156),Vector2i(8176,8177),Vector2i(8181,8181),Vector2i(8191,8207),Vector2i(8232,8239),Vector2i(8287,8303),Vector2i(8306,8307),Vector2i(8335,8335),Vector2i(8349,8351),Vector2i(8385,8399),Vector2i(8433,8447),Vector2i(8588,8591),Vector2i(9258,9279),Vector2i(9291,9311),Vector2i(11124,11125),Vector2i(11158,11158),Vector2i(11508,11512),Vector2i(11558,11558),Vector2i(11560,11564),Vector2i(11566,11567),Vector2i(11624,11630),Vector2i(11633,11646),Vector2i(11671,11679),Vector2i(11687,11687),Vector2i(11695,11695),Vector2i(11703,11703),Vector2i(11711,11711),Vector2i(11719,11719),Vector2i(11727,11727),Vector2i(11735,11735),Vector2i(11743,11743),Vector2i(11870,11903),Vector2i(11930,11930),Vector2i(12020,12031),Vector2i(12246,12271),Vector2i(12288,12288),Vector2i(12352,12352),Vector2i(12439,12440),Vector2i(12544,12548),Vector2i(12592,12592),Vector2i(12687,12687),Vector2i(12774,12782),Vector2i(12831,12831),Vector2i(42125,42127),Vector2i(42183,42191),Vector2i(42540,42559),Vector2i(42744,42751),Vector2i(42958,42959),Vector2i(42962,42962),Vector2i(42964,42964),Vector2i(42973,42993),Vector2i(43053,43055),Vector2i(43066,43071),Vector2i(43128,43135),Vector2i(43206,43213),Vector2i(43226,43231),Vector2i(43348,43358),Vector2i(43389,43391),Vector2i(43470,43470),Vector2i(43482,43485),Vector2i(43519,43519),Vector2i(43575,43583),Vector2i(43598,43599),Vector2i(43610,43611),Vector2i(43715,43738),Vector2i(43767,43776),Vector2i(43783,43784),Vector2i(43791,43792),Vector2i(43799,43807),Vector2i(43815,43815),Vector2i(43823,43823),Vector2i(43884,43887),Vector2i(44014,44015),Vector2i(44026,44031),Vector2i(55204,55215),Vector2i(55239,55242),Vector2i(55292,63743),Vector2i(64110,64111),Vector2i(64218,64255),Vector2i(64263,64274),Vector2i(64280,64284),Vector2i(64311,64311),Vector2i(64317,64317),Vector2i(64319,64319),Vector2i(64322,64322),Vector2i(64325,64325),Vector2i(64451,64466),Vector2i(64912,64913),Vector2i(64968,64974),Vector2i(64976,65007),Vector2i(65050,65055),Vector2i(65107,65107),Vector2i(65127,65127),Vector2i(65132,65135),Vector2i(65141,65141),Vector2i(65277,65280),Vector2i(65471,65473),Vector2i(65480,65481),Vector2i(65488,65489),Vector2i(65496,65497),Vector2i(65501,65503),Vector2i(65511,65511),Vector2i(65519,65531),Vector2i(65534,65535),Vector2i(65548,65548),Vector2i(65575,65575),Vector2i(65595,65595),Vector2i(65598,65598),Vector2i(65614,65615),Vector2i(65630,65663),Vector2i(65787,65791),Vector2i(65795,65798),Vector2i(65844,65846),Vector2i(65935,65935),Vector2i(65949,65951),Vector2i(65953,65999),Vector2i(66046,66175),Vector2i(66205,66207),Vector2i(66257,66271),Vector2i(66300,66303),Vector2i(66340,66348),Vector2i(66379,66383),Vector2i(66427,66431),Vector2i(66462,66462),Vector2i(66500,66503),Vector2i(66518,66559),Vector2i(66718,66719),Vector2i(66730,66735),Vector2i(66772,66775),Vector2i(66812,66815),Vector2i(66856,66863),Vector2i(66916,66926),Vector2i(66939,66939),Vector2i(66955,66955),Vector2i(66963,66963),Vector2i(66966,66966),Vector2i(66978,66978),Vector2i(66994,66994),Vector2i(67002,67002),Vector2i(67005,67007),Vector2i(67060,67071),Vector2i(67383,67391),Vector2i(67414,67423),Vector2i(67432,67455),Vector2i(67462,67462),Vector2i(67505,67505),Vector2i(67515,67583),Vector2i(67590,67591),Vector2i(67593,67593),Vector2i(67638,67638),Vector2i(67641,67643),Vector2i(67645,67646),Vector2i(67670,67670),Vector2i(67743,67750),Vector2i(67760,67807),Vector2i(67827,67827),Vector2i(67830,67834),Vector2i(67868,67870),Vector2i(67898,67902),Vector2i(67904,67967),Vector2i(68024,68027),Vector2i(68048,68049),Vector2i(68100,68100),Vector2i(68103,68107),Vector2i(68116,68116),Vector2i(68120,68120),Vector2i(68150,68151),Vector2i(68155,68158),Vector2i(68169,68175),Vector2i(68185,68191),Vector2i(68256,68287),Vector2i(68327,68330),Vector2i(68343,68351),Vector2i(68406,68408),Vector2i(68438,68439),Vector2i(68467,68471),Vector2i(68498,68504),Vector2i(68509,68520),Vector2i(68528,68607),Vector2i(68681,68735),Vector2i(68787,68799),Vector2i(68851,68857),Vector2i(68904,68911),Vector2i(68922,68927),Vector2i(68966,68968),Vector2i(68998,69005),Vector2i(69008,69215),Vector2i(69247,69247),Vector2i(69290,69290),Vector2i(69294,69295),Vector2i(69298,69313),Vector2i(69317,69371),Vector2i(69416,69423),Vector2i(69466,69487),Vector2i(69514,69551),Vector2i(69580,69599),Vector2i(69623,69631),Vector2i(69710,69713),Vector2i(69750,69758),Vector2i(69821,69821),Vector2i(69827,69839),Vector2i(69865,69871),Vector2i(69882,69887),Vector2i(69941,69941),Vector2i(69960,69967),Vector2i(70007,70015),Vector2i(70112,70112),Vector2i(70133,70143),Vector2i(70162,70162),Vector2i(70210,70271),Vector2i(70279,70279),Vector2i(70281,70281),Vector2i(70286,70286),Vector2i(70302,70302),Vector2i(70314,70319),Vector2i(70379,70383),Vector2i(70394,70399),Vector2i(70404,70404),Vector2i(70413,70414),Vector2i(70417,70418),Vector2i(70441,70441),Vector2i(70449,70449),Vector2i(70452,70452),Vector2i(70458,70458),Vector2i(70469,70470),Vector2i(70473,70474),Vector2i(70478,70479),Vector2i(70481,70486),Vector2i(70488,70492),Vector2i(70500,70501),Vector2i(70509,70511),Vector2i(70517,70527),Vector2i(70538,70538),Vector2i(70540,70541),Vector2i(70543,70543),Vector2i(70582,70582),Vector2i(70593,70593),Vector2i(70595,70596),Vector2i(70598,70598),Vector2i(70603,70603),Vector2i(70614,70614),Vector2i(70617,70624),Vector2i(70627,70655),Vector2i(70748,70748),Vector2i(70754,70783),Vector2i(70856,70863),Vector2i(70874,71039),Vector2i(71094,71095),Vector2i(71134,71167),Vector2i(71237,71247),Vector2i(71258,71263),Vector2i(71277,71295),Vector2i(71354,71359),Vector2i(71370,71375),Vector2i(71396,71423),Vector2i(71451,71452),Vector2i(71468,71471),Vector2i(71495,71679),Vector2i(71740,71839),Vector2i(71923,71934),Vector2i(71943,71944),Vector2i(71946,71947),Vector2i(71956,71956),Vector2i(71959,71959),Vector2i(71990,71990),Vector2i(71993,71994),Vector2i(72007,72015),Vector2i(72026,72095),Vector2i(72104,72105),Vector2i(72152,72153),Vector2i(72165,72191),Vector2i(72264,72271),Vector2i(72355,72367),Vector2i(72441,72447),Vector2i(72458,72639),Vector2i(72674,72687),Vector2i(72698,72703),Vector2i(72713,72713),Vector2i(72759,72759),Vector2i(72774,72783),Vector2i(72813,72815),Vector2i(72848,72849),Vector2i(72872,72872),Vector2i(72887,72959),Vector2i(72967,72967),Vector2i(72970,72970),Vector2i(73015,73017),Vector2i(73019,73019),Vector2i(73022,73022),Vector2i(73032,73039),Vector2i(73050,73055),Vector2i(73062,73062),Vector2i(73065,73065),Vector2i(73103,73103),Vector2i(73106,73106),Vector2i(73113,73119),Vector2i(73130,73439),Vector2i(73465,73471),Vector2i(73489,73489),Vector2i(73531,73533),Vector2i(73563,73647),Vector2i(73649,73663),Vector2i(73714,73726),Vector2i(74650,74751),Vector2i(74863,74863),Vector2i(74869,74879),Vector2i(75076,77711),Vector2i(77811,77823),Vector2i(78896,78911),Vector2i(78934,78943),Vector2i(82939,82943),Vector2i(83527,90367),Vector2i(90426,92159),Vector2i(92729,92735),Vector2i(92767,92767),Vector2i(92778,92781),Vector2i(92863,92863),Vector2i(92874,92879),Vector2i(92910,92911),Vector2i(92918,92927),Vector2i(92998,93007),Vector2i(93018,93018),Vector2i(93026,93026),Vector2i(93048,93052),Vector2i(93072,93503),Vector2i(93562,93759),Vector2i(93851,93951),Vector2i(94027,94030),Vector2i(94088,94094),Vector2i(94112,94175),Vector2i(94181,94191),Vector2i(94194,94207),Vector2i(100344,100351),Vector2i(101590,101630),Vector2i(101641,110575),Vector2i(110580,110580),Vector2i(110588,110588),Vector2i(110591,110591),Vector2i(110883,110897),Vector2i(110899,110927),Vector2i(110931,110932),Vector2i(110934,110947),Vector2i(110952,110959),Vector2i(111356,113663),Vector2i(113771,113775),Vector2i(113789,113791),Vector2i(113801,113807),Vector2i(113818,113819),Vector2i(113824,117759),Vector2i(118010,118015),Vector2i(118452,118527),Vector2i(118574,118575),Vector2i(118599,118607),Vector2i(118724,118783),Vector2i(119030,119039),Vector2i(119079,119080),Vector2i(119155,119162),Vector2i(119275,119295),Vector2i(119366,119487),Vector2i(119508,119519),Vector2i(119540,119551),Vector2i(119639,119647),Vector2i(119673,119807),Vector2i(119893,119893),Vector2i(119965,119965),Vector2i(119968,119969),Vector2i(119971,119972),Vector2i(119975,119976),Vector2i(119981,119981),Vector2i(119994,119994),Vector2i(119996,119996),Vector2i(120004,120004),Vector2i(120070,120070),Vector2i(120075,120076),Vector2i(120085,120085),Vector2i(120093,120093),Vector2i(120122,120122),Vector2i(120127,120127),Vector2i(120133,120133),Vector2i(120135,120137),Vector2i(120145,120145),Vector2i(120486,120487),Vector2i(120780,120781),Vector2i(121484,121498),Vector2i(121504,121504),Vector2i(121520,122623),Vector2i(122655,122660),Vector2i(122667,122879),Vector2i(122887,122887),Vector2i(122905,122906),Vector2i(122914,122914),Vector2i(122917,122917),Vector2i(122923,122927),Vector2i(122990,123022),Vector2i(123024,123135),Vector2i(123181,123183),Vector2i(123198,123199),Vector2i(123210,123213),Vector2i(123216,123535),Vector2i(123567,123583),Vector2i(123642,123646),Vector2i(123648,124111),Vector2i(124154,124367),Vector2i(124411,124414),Vector2i(124416,124895),Vector2i(124903,124903),Vector2i(124908,124908),Vector2i(124911,124911),Vector2i(124927,124927),Vector2i(125125,125126),Vector2i(125143,125183),Vector2i(125260,125263),Vector2i(125274,125277),Vector2i(125280,126064),Vector2i(126133,126208),Vector2i(126270,126463),Vector2i(126468,126468),Vector2i(126496,126496),Vector2i(126499,126499),Vector2i(126501,126502),Vector2i(126504,126504),Vector2i(126515,126515),Vector2i(126520,126520),Vector2i(126522,126522),Vector2i(126524,126529),Vector2i(126531,126534),Vector2i(126536,126536),Vector2i(126538,126538),Vector2i(126540,126540),Vector2i(126544,126544),Vector2i(126547,126547),Vector2i(126549,126550),Vector2i(126552,126552),Vector2i(126554,126554),Vector2i(126556,126556),Vector2i(126558,126558),Vector2i(126560,126560),Vector2i(126563,126563),Vector2i(126565,126566),Vector2i(126571,126571),Vector2i(126579,126579),Vector2i(126584,126584),Vector2i(126589,126589),Vector2i(126591,126591),Vector2i(126602,126602),Vector2i(126620,126624),Vector2i(126628,126628),Vector2i(126634,126634),Vector2i(126652,126703),Vector2i(126706,126975),Vector2i(127020,127023),Vector2i(127124,127135),Vector2i(127151,127152),Vector2i(127168,127168),Vector2i(127184,127184),Vector2i(127222,127231),Vector2i(127406,127461),Vector2i(127491,127503),Vector2i(127548,127551),Vector2i(127561,127567),Vector2i(127570,127583),Vector2i(127590,127743),Vector2i(128728,128731),Vector2i(128749,128751),Vector2i(128765,128767),Vector2i(128887,128890),Vector2i(128986,128991),Vector2i(129004,129007),Vector2i(129009,129023),Vector2i(129036,129039),Vector2i(129096,129103),Vector2i(129114,129119),Vector2i(129160,129167),Vector2i(129198,129199),Vector2i(129212,129215),Vector2i(129218,129279),Vector2i(129620,129631),Vector2i(129646,129647),Vector2i(129661,129663),Vector2i(129674,129678),Vector2i(129735,129741),Vector2i(129757,129758),Vector2i(129770,129775),Vector2i(129785,129791),Vector2i(129939,129939),Vector2i(130042,131071),Vector2i(173792,173823),Vector2i(177978,177983),Vector2i(178206,178207),Vector2i(183970,183983),Vector2i(191457,191471),Vector2i(192094,194559),Vector2i(195102,196607),Vector2i(201547,201551),Vector2i(205744,917759),Vector2i(918000,1114111)]
static func printable(value: Variant) -> bool:
	if not value is String or value.strip_edges().is_empty():
		return false
	for index in value.length():
		var code: int = value.unicode_at(index)
		for span: Vector2i in NONPRINTABLE:
			if code >= span.x and code <= span.y:
				return false
	return true

static func structure(value: Variant) -> String:
	if not value is Dictionary or value.get("schema") not in [SCHEMA, LEGACY_SCHEMA]:
		return "JSON形式が異なります"
	for key in ["map_id", "map_revision"]:
		if not printable(value.get(key)):
			return "マップ識別子が不正です"
	if not value.get("targets") is Array or not value.get("cuts") is Array or value.targets.size() > 1000 or value.cuts.size() > 2000:
		return "注視点・カット配列が不正です"
	var targets := {}
	var cuts := {}
	for target in value.targets:
		if not target is Dictionary or not printable(target.get("id")) or targets.has(target.id):
			return "注視点IDが空または重複しています"
		if not vector(target.get("point"), 3) or not vector(target.get("direction"), 2):
			return "注視点の座標が不正です"
		if target.has("focus_only"):
			if not target.focus_only is bool: return "注視方向の指定有無が不正です"
			if target.focus_only and (float(target.direction[0]) != 0 or float(target.direction[1]) != -1): return "焦点のみの互換方向は [0, -1] 固定です"
		if Vector2(target.direction[0], target.direction[1]).length() < 0.01:
			return "方向がゼロです"
		targets[target.id] = target
	for cut in value.cuts:
		if not cut is Dictionary or not printable(cut.get("id")) or cuts.has(cut.id):
			return "カットIDが空または重複しています"
		if not printable(cut.get("target_id")) or not targets.has(cut.target_id):
			return "参照先の注視点がありません"
		if not vector(cut.get("camera"), 3) or not vector(cut.get("look_at"), 3):
			return "カメラ座標が不正です"
		if C.vector3(cut.camera).distance_to(C.vector3(cut.look_at)) < 0.001:
			return "視線方向がゼロです"
		if value.schema == LEGACY_SCHEMA and C.vector3(cut.look_at).distance_to(C.vector3(targets[cut.target_id].point)) > 0.0001:
			return "カットと注視点の座標が一致しません"
		if not number(cut.get("duration")) or cut.duration <= 0 or cut.duration > 600:
			return "尺は0秒より長く600秒以下です"
		if not number(cut.get("fov")) or cut.fov < 15 or cut.fov > 100:
			return "画角は15〜100度です"
		if not cut.get("preset") is String:
			return "候補名がありません"
		if not Presets.metadata_valid(cut):
			return "構図プリセットの識別子が不正です"
		if cut.has("motion"):
			var err := Motion.structure(cut.motion)
			if not err.is_empty(): return err
		cuts[cut.id] = true
	var actors = value.get("actors", [] if value.schema == LEGACY_SCHEMA else null)
	if not actors is Array or actors.size() > Actors.MAX_ACTORS:
		return "仮人物の配列が不正です"
	var actor_ids := {}
	for actor in actors:
		if not actor is Dictionary or not Actors._id_ok(actor.get("id")) or actor_ids.has(actor.id):
			return "仮人物IDが不正または重複しています"
		if not vector(actor.get("point"), 3) or not Actors._height_ok(actor.get("height")) or not Actors._elevation_ok(actor.get("elevation")) or not Actors._color_ok(actor.get("color")) or not Actors._profile_ok(actor.get("profile", "neutral")):
			return "仮人物の座標・身長・高さ・色が不正です"
		actor_ids[actor.id] = true
	return ""

func subject_for(cut: Dictionary) -> Vector3:
	for target: Dictionary in data.targets:
		if target.id == cut.target_id:
			return C.vector3(target.point)
	return Vector3(INF, INF, INF)

func replace(value: Variant, adapter: Node3D) -> String:
	var error := structure(value)
	if not error.is_empty():
		return error
	if value.map_id != data.map_id or value.map_revision != data.map_revision:
		return "マップIDまたは形状の版が一致しません"
	for target in value.targets:
		var at: Dictionary = adapter.target_at(Vector2(target.point[0], target.point[2]))
		if not at.ok or C.vector3(target.point).distance_to(at.get("point", Vector3.ZERO)) > 0.12:
			return "注視点を実マップで再確認できません: " + target.id
	for cut in value.cuts:
		var subject := Vector3.ZERO
		for target: Dictionary in value.targets:
			if target.id == cut.target_id:
				subject = C.vector3(target.point)
		var verdict: Dictionary = adapter.validate(C.vector3(cut.camera), subject, cut.fov, C.vector3(cut.look_at))
		if not verdict.ok:
			return cut.id + ": " + verdict.reason
		if cut.has("motion"):
			var motion_result := Motion.validate(adapter,cut,subject,cut.motion)
			if not motion_result.ok: return cut.id + ": " + motion_result.reason
	# The temporary actor model validates actual support without touching the live layout.
	var staged := Actors.new()
	adapter.add_child(staged)
	staged.bind_adapter(adapter)
	var actor_ok := staged.replace(value.get("actors", []))
	var accepted_actors := staged.snapshot()
	staged.free()
	if not actor_ok:
		return "仮人物の配置を実マップで確認できません"
	# Transactional: nothing changes until every check succeeds.
	data = value.duplicate(true)
	data.schema = SCHEMA
	data.actors = accepted_actors
	next_target = 1
	next_cut = 1
	for target in data.targets:
		if target.id.begins_with("t"):
			next_target = maxi(next_target, target.id.substr(1).to_int() + 1)
	for cut in data.cuts:
		if cut.id.begins_with("c"):
			next_cut = maxi(next_cut, cut.id.substr(1).to_int() + 1)
	return ""

func save_file(path: String) -> String:
	var error := structure(data)
	if not error.is_empty():
		return error
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return "保存できません: " + error_string(FileAccess.get_open_error())
	file.store_string(JSON.stringify(data, "  ", true, true))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return "保存できません: " + error_string(write_error)
	var code := DirAccess.rename_absolute(temporary, path)
	return "" if code == OK else "保存できません: " + error_string(code)

func load_file(path: String, adapter: Node3D) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 4000000:
		return "ファイルがないか大きすぎます"
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return "JSONの形式を確認してください（%d行目）: %s" % [parser.get_error_line() + 1, parser.get_error_message()]
	return replace(parser.data, adapter)
