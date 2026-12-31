// 挨打闪白的强度藏在颜色的红里：r = 8 × round(强度 × 15) + 真正的红。GDScript 那头见 SpiderArt.pack_flash()。
float flash_of(inout float red) {
	float n = floor(red / 8.0);
	red -= n * 8.0;
	return n / 15.0;
}
