# 使用者上傳的圖片只走經過模糊測試的解碼器，擋掉 PDF、SVG、ImageMagick 等高風險格式
require "vips"
Vips.block_untrusted(true) if Vips.at_least_libvips?(8, 13)
Vips.cache_set_max(50)
Vips.cache_set_max_mem(64 * 1024 * 1024)
