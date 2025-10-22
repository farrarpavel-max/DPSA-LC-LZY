function y0 = interpol(x, y, x0)
% 一维线性插值：顺序查找
% x0：任意维度数组
% Yuan 20230428

n = length(x);
y0 = zeros(size(x0));

for k = 1 : numel(x0)
    xc = x0(k);
    if x(1) > xc
        y0(k) = y(1);
    elseif x(end) <= xc
        y0(k) = y(end);
    else
        for i = 2 : n
            if x(i) > xc
                y0(k) = (y(i) - y(i - 1)) / (x(i) - x(i - 1)) * xc - (x(i - 1) * y(i) - x(i) * y(i - 1)) / (x(i) - x(i - 1));
                break
            end
        end
    end
end

end