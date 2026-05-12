DROP PROCEDURE IF EXISTS ProcessPayment;

DELIMITER //

CREATE PROCEDURE ProcessPayment(
    IN p_patient_id INT,
    IN p_amount DECIMAL(18,2),
    OUT p_status_message VARCHAR(255)
)
BEGIN
    -- Khai báo biến cục bộ chứa số dư ví hiện tại
    DECLARE v_current_balance DECIMAL(18,2);

    -- 1. Bẫy lỗi dữ liệu đầu vào :Không cho phép truyền số âm hoặc bằng 0
    IF p_amount <= 0 THEN
        SET p_status_message = 'Lỗi: Số tiền thanh toán phải lớn hơn 0.';
    ELSE 
        -- Khai báo khối xử lý ngoại lệ tự động (Bảo vệ tình huống 1: Lỗi hệ thống bất ngờ)
        BEGIN
            DECLARE EXIT HANDLER FOR SQLEXCEPTION
            BEGIN
                ROLLBACK;
                SET p_status_message = 'Lỗi: Hệ thống gặp sự cố, giao dịch đã bị hoàn tác an toàn.';
            END;

            -- MỐC KHỞI TẠO: Bắt đầu giao dịch thống nhất
            START TRANSACTION;

                -- Lấy số dư hiện tại và khóa record để ngăn các giao dịch khác tranh chấp
                SELECT balance INTO v_current_balance 
                FROM Wallets 
                WHERE patient_id = p_patient_id 
                FOR UPDATE;

                -- 2. Đối chiếu nghiệp vụ (Bảo vệ tình huống 2: Số dư ví không đủ)
                IF v_current_balance < p_amount THEN
                    -- MỐC HOÀN TÁC: Chủ động hủy giao dịch
                    SET p_status_message = 'Lỗi: Số dư ví không đủ để thực hiện thanh toán.';
                    ROLLBACK;
                ELSE
                    -- Xử lý cập nhật dữ liệu khi qua tất cả các chốt chặn
                    -- Thao tác 1: Trừ tiền ví
                    UPDATE Wallets 
                    SET balance = balance - p_amount 
                    WHERE patient_id = p_patient_id;

                    -- Thao tác 2: Giảm trừ công nợ
                    UPDATE Patient_Invoices 
                    SET total_due = total_due - p_amount 
                    WHERE patient_id = p_patient_id;

                    -- MỐC XÁC NHẬN: Lưu thay đổi vĩnh viễn
                    SET p_status_message = 'Giao dịch thanh toán thành công.';
                    COMMIT;
                END IF;
        END;
    END IF;
END //

DELIMITER ;




-- Kịch bản 1: Giao dịch hợp lệ (Đủ tiền thanh toán)
CALL ProcessPayment(1, 50000.00, @status_success);
SELECT @status_success AS Result_Scenario_1;


-- Kịch bản 2: Chặn lỗi số dư ví không đủ
CALL ProcessPayment(2, 1000000.00, @status_insufficient);
SELECT @status_insufficient AS Result_Scenario_2;


-- Kịch bản 3: Bẫy lỗi dữ liệu độc hại (Truyền số tiền âm)
CALL ProcessPayment(3, -50000.00, @status_invalid_amount);
SELECT @status_invalid_amount AS Result_Scenario_3;
