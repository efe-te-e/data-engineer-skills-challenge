-- 1.2 Orders without payments
--
-- Orders(OrderID, CustomerID, OrderDate)
-- Payments(PaymentID, CustomerID, PaymentDate, Amount)
--
-- Customers who have placed an order but have never made a payment.
--
-- NOT EXISTS is the primary form: it short-circuits per row (stops at the
-- first matching payment) and never needs a NULL check the way a LEFT JOIN
-- does if you're not careful.

SELECT DISTINCT o.CustomerID
FROM Orders o
WHERE NOT EXISTS (
    SELECT 1
    FROM Payments p
    WHERE p.CustomerID = o.CustomerID
);

-- Equivalent LEFT JOIN form, for reference:
--
-- SELECT DISTINCT o.CustomerID
-- FROM Orders o
-- LEFT JOIN Payments p ON p.CustomerID = o.CustomerID
-- WHERE p.CustomerID IS NULL;
