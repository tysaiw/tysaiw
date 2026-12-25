module Inventory
  # 所有庫存變動的唯一入口。
  #
  # 每個方法都先依 id 順序鎖住規格（避免互相等待造成死結），改完數量後寫一筆異動。
  # 訂單明細的 stock_state 記錄走到哪一步，所以同一個動作重複執行不會重複扣庫存。
  module Ledger
    # 新增訂單明細時，外鍵會對規格加 KEY SHARE 鎖。用一般的 FOR UPDATE 會和它互卡，
    # 兩張同時成立的訂單就可能死結；這個鎖不衝突，又能擋住其他人改數量。
    ROW_LOCK = "FOR NO KEY UPDATE"

    module_function

    # 下單：保留庫存。任何一項不足就整張訂單失敗。
    def reserve!(order)
      with_locked_items(order, states: %w[none]) do |items, variants|
        shortages = items.group_by(&:variant_id).filter_map do |variant_id, rows|
          variant = variants.fetch(variant_id)
          requested = rows.sum(&:quantity)
          { title: variant.full_title, requested:, available: [ variant.available, 0 ].max } if variant.available < requested
        end
        raise InsufficientStock.new(shortages) if shortages.any?

        items.each do |item|
          move!(variants.fetch(item.variant_id), kind: "reserve", reserved: item.quantity, order:)
          item.update!(stock_state: "reserved")
        end
      end
    end

    # 取消或逾期：放掉保留
    def release!(order)
      with_locked_items(order, states: %w[reserved]) do |items, variants|
        items.each do |item|
          move!(variants.fetch(item.variant_id), kind: "release", reserved: -item.quantity, order:)
          item.update!(stock_state: "released")
        end
      end
    end

    # 付款成功：把保留轉成售出
    def commit!(order)
      with_locked_items(order, states: %w[reserved]) do |items, variants|
        items.each do |item|
          move!(variants.fetch(item.variant_id), kind: "sale", on_hand: -item.quantity, reserved: -item.quantity, order:)
          item.update!(stock_state: "sold")
        end
      end
    end

    # 訂單逾期後才收到款項：庫存還在就補回來，不夠就回傳 false 讓人處理
    def reclaim!(order)
      with_locked_items(order, states: %w[released]) do |items, variants|
        needed = items.group_by(&:variant_id).transform_values { |rows| rows.sum(&:quantity) }
        next false if needed.any? { |variant_id, quantity| variants.fetch(variant_id).available < quantity }

        items.each do |item|
          move!(variants.fetch(item.variant_id), kind: "sale", on_hand: -item.quantity, order:, note: "逾期後付款")
          item.update!(stock_state: "sold")
        end
        true
      end
    end

    # 退貨入庫
    def restock!(order, user: nil)
      with_locked_items(order, states: %w[sold]) do |items, variants|
        items.each do |item|
          move!(variants.fetch(item.variant_id), kind: "restock", on_hand: item.quantity, order:, user:)
          item.update!(stock_state: "released")
        end
      end
    end

    def receive!(variant, quantity, user: nil, note: "")
      raise ArgumentError, "數量必須大於 0" unless quantity.positive?

      with_locked_variant(variant) { |locked| move!(locked, kind: "receive", on_hand: quantity, user:, note:) }
    end

    # 盤點：直接指定實際數量
    def set_on_hand!(variant, target, user: nil, note: "")
      with_locked_variant(variant) do |locked|
        if target < locked.reserved
          raise InsufficientStock.new([ { title: locked.full_title, requested: target, available: locked.reserved } ]),
            "有 #{locked.reserved} 件被未付款訂單保留，庫存不能低於這個數量"
        end
        delta = target - locked.on_hand
        next locked if delta.zero?

        move!(locked, kind: "adjust", on_hand: delta, user:, note:)
      end
    end

    # 依差額調整。編輯商品時用這個，期間若有人下單，不會把賣掉的又加回來
    def adjust!(variant, delta, user: nil, note: "")
      return variant if delta.zero?

      with_locked_variant(variant) do |locked|
        if locked.on_hand + delta < locked.reserved
          reason = locked.reserved.positive? ? "有 #{locked.reserved} 件被未付款訂單保留，庫存不能低於這個數量" : "現有 #{locked.on_hand} 件，不能減掉 #{-delta} 件"
          raise InsufficientStock.new([ { title: locked.full_title, requested: -delta, available: locked.available } ]), "「#{locked.full_title}」#{reason}"
        end
        move!(locked, kind: delta.positive? ? "receive" : "adjust", on_hand: delta, user:, note:)
      end
    end

    def with_locked_variant(variant)
      result = Variant.transaction { yield Variant.lock(ROW_LOCK).find(variant.id) }
      variant.reload
      result
    end

    def with_locked_items(order, states:)
      OrderItem.transaction do
        items = order.order_items.where(stock_state: states).where.not(variant_id: nil).order(:id).to_a
        variants = Variant.where(id: items.map(&:variant_id).uniq).order(:id).lock(ROW_LOCK).includes(:product).index_by(&:id)
        items = items.select { |item| variants[item.variant_id]&.track_inventory? }
        yield items, variants
      end
    end

    # on_hand 與 reserved 在模型上是唯讀的，只有這裡能改。數量不合理時由資料庫的 CHECK 擋下
    def move!(variant, kind:, on_hand: 0, reserved: 0, order: nil, user: nil, note: "")
      Variant.where(id: variant.id).update_all(
        [ "on_hand = on_hand + ?, reserved = reserved + ?, updated_at = ?", on_hand, reserved, Time.current ]
      )
      variant.reload
      InventoryMovement.create!(variant:, order:, user:, kind:, note: note.to_s.first(200),
        on_hand_delta: on_hand, reserved_delta: reserved,
        on_hand_after: variant.on_hand, reserved_after: variant.reserved, created_at: Time.current)
      variant
    end

    private_class_method :with_locked_variant, :with_locked_items, :move!
  end
end
